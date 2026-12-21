import 'package:clock/clock.dart';

import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:fs_core/fs_core.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../../core/providers.dart';
import '../auth/step_up.dart';
import '../family/add_child_dialog.dart';

/// Parent side of pairing: pick child + features, show a short-lived QR/code, then confirm the device
/// that redeemed it.
class PairDeviceScreen extends ConsumerStatefulWidget {
  const PairDeviceScreen({super.key, this.pollInterval = const Duration(seconds: 3)});

  final Duration pollInterval;

  @override
  ConsumerState<PairDeviceScreen> createState() => _PairDeviceScreenState();
}

class _PairDeviceScreenState extends ConsumerState<PairDeviceScreen> {
  String? _childId;
  final Set<Capability> _capabilities = {Capability.deviceStatus};
  PairingRequestCreated? _request;
  Set<String> _knownDeviceIds = {};
  Device? _candidate;
  bool _busy = false;
  String? _error;
  bool _needsEmailVerification = false;
  Timer? _ticker;
  Timer? _poller;

  @override
  void dispose() {
    _stopTimers();
    super.dispose();
  }

  void _stopTimers() {
    _ticker?.cancel();
    _poller?.cancel();
  }

  bool get _expired => _request != null && clock.now().isAfter(_request!.expiresAt);

  Future<void> _createCode(Family family) async {
    setState(() {
      _busy = true;
      _error = null;
      _candidate = null;
    });
    final api = ref.read(parentApiProvider);
    try {
      _knownDeviceIds = (await api.listDevices(family.id)).map((d) => d.id).toSet();
      if (!mounted) return;
      final req = await withStepUp(
        context,
        ref,
        () => api.createPairingRequest(family.id, _childId!, _capabilities.toList()),
      );
      if (req == null || !mounted) return;
      setState(() => _request = req);
      _stopTimers();
      _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
        if (mounted) setState(() {});
        if (_expired) _poller?.cancel();
      });
      _poller = Timer.periodic(widget.pollInterval, (_) => _poll(family.id));
    } on ApiException catch (e) {
      setState(() {
        _error = e.message;
        _needsEmailVerification = e.code == ApiErrorCodes.emailNotVerified;
      });
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _poll(String familyId) async {
    try {
      final devices = await ref.read(parentApiProvider).listDevices(familyId);
      final found = devices
          .where(
            (d) =>
                !_knownDeviceIds.contains(d.id) &&
                d.status == DeviceStatus.pendingConfirmation &&
                d.childProfileId == _childId,
          )
          .firstOrNull;
      if (found != null && mounted) {
        _stopTimers();
        setState(() => _candidate = found);
      }
    } on ApiException {
      // Transient; keep polling until the code expires.
    }
  }

  Future<void> _decide(Family family, {required bool confirm}) async {
    final device = _candidate!;
    setState(() => _busy = true);
    final api = ref.read(parentApiProvider);
    try {
      if (confirm) {
        await api.confirmDevice(device.id);
      } else {
        await api.unlinkDevice(device.id);
      }
      ref.invalidate(familyDevicesProvider(family.id));
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(confirm ? '${device.deviceName} is now linked' : 'Device rejected')));
      context.pop();
    } on ApiException catch (e) {
      setState(() {
        _error = e.message;
        _busy = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final family = ref.watch(currentFamilyProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Pair a device')),
      body: family.when(
        loading: () => const FsLoadingView(),
        error: (e, _) =>
            FsErrorView(message: 'Could not load your family', onRetry: () => ref.invalidate(currentFamilyProvider)),
        data: (f) => f == null ? const FsErrorView(message: 'Create a family first') : _body(context, f),
      ),
    );
  }

  Widget _body(BuildContext context, Family family) {
    final Widget content;
    if (_candidate != null) {
      content = _confirmCard(family);
    } else if (_request != null) {
      content = _codeCard(family);
    } else {
      content = _setupCard(family);
    }
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        content,
        if (_error != null)
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: Text(_error!, style: const TextStyle(color: FsColors.danger)),
          ),
        if (_needsEmailVerification)
          TextButton(
            key: const Key('pair.verifyEmail'),
            onPressed: () async {
              await context.push('/verify-email');
              if (mounted) setState(() => _needsEmailVerification = false);
            },
            child: const Text('Verify email now'),
          ),
      ],
    );
  }

  Widget _setupCard(Family family) {
    final children = family.children;
    if (_childId != null && !children.any((c) => c.id == _childId)) _childId = null;
    _childId ??= children.length == 1 ? children.first.id : null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        FsCard(
          title: 'Whose device is this?',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              RadioGroup<String>(
                groupValue: _childId,
                onChanged: (v) => setState(() => _childId = v),
                child: Column(
                  children: [
                    for (final c in children)
                      RadioListTile<String>(
                        key: Key('pair.child.${c.id}'),
                        contentPadding: EdgeInsets.zero,
                        value: c.id,
                        title: Text(c.displayName),
                      ),
                  ],
                ),
              ),
              OutlinedButton.icon(
                key: const Key('pair.addChild'),
                onPressed: () async {
                  final child = await showAddChildDialog(context, ref, family.id);
                  if (child != null) setState(() => _childId = child.id);
                },
                icon: const Icon(Icons.add),
                label: const Text('Add a child'),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        FsCard(
          title: 'Features to request',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Your child will see this list before agreeing. Each feature still needs '
                'its own permission on their phone.',
              ),
              for (final c in Capability.values)
                CheckboxListTile(
                  key: Key('pair.cap.${c.wireName}'),
                  contentPadding: EdgeInsets.zero,
                  value: _capabilities.contains(c),
                  title: Text(c.label),
                  onChanged: c == Capability.deviceStatus
                      ? null // always requested
                      : (on) => setState(() => on == true ? _capabilities.add(c) : _capabilities.remove(c)),
                ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        FilledButton(
          key: const Key('pair.create'),
          onPressed: _busy || _childId == null ? null : () => _createCode(family),
          child: const Text('Create pairing code'),
        ),
      ],
    );
  }

  Widget _codeCard(Family family) {
    final req = _request!;
    final remaining = req.expiresAt.difference(clock.now());
    if (_expired) {
      return FsCard(
        child: FsEmptyView(
          icon: Icons.timer_off_outlined,
          title: 'Code expired',
          message: 'Pairing codes work for a few minutes only. Create a new one.',
          action: FilledButton(
            key: const Key('pair.recreate'),
            onPressed: _busy ? null : () => _createCode(family),
            child: const Text('Create new code'),
          ),
        ),
      );
    }
    return FsCard(
      title: 'Scan with the child app',
      child: Column(
        children: [
          Semantics(
            label: 'Pairing QR code',
            child: QrImageView(data: req.qrPayload, size: 220, backgroundColor: Colors.white),
          ),
          const SizedBox(height: 12),
          const Text('Or enter this code in the child app:'),
          const SizedBox(height: 4),
          SelectableText(
            req.pairingCode,
            key: const Key('pair.code'),
            style: Theme.of(context).textTheme.headlineSmall?.copyWith(letterSpacing: 2, fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 8),
          Text('Expires in ${countdown(remaining)}', style: const TextStyle(color: FsColors.muted)),
          const SizedBox(height: 16),
          const Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              SizedBox.square(dimension: 16, child: CircularProgressIndicator(strokeWidth: 2)),
              SizedBox(width: 8),
              Flexible(child: Text('Waiting for the child device…')),
            ],
          ),
        ],
      ),
    );
  }

  Widget _confirmCard(Family family) {
    final d = _candidate!;
    return FsCard(
      title: 'Confirm this device',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          FsInfoRow(label: 'Device', value: d.deviceName, icon: Icons.phone_android),
          if (d.deviceModel != null) FsInfoRow(label: 'Model', value: d.deviceModel!, icon: Icons.smartphone),
          const SizedBox(height: 8),
          const Text('Only confirm if this is the phone you are setting up right now.'),
          const SizedBox(height: 16),
          FilledButton(
            key: const Key('pair.confirm'),
            onPressed: _busy ? null : () => _decide(family, confirm: true),
            child: const Text('Confirm'),
          ),
          const SizedBox(height: 8),
          OutlinedButton(
            key: const Key('pair.reject'),
            onPressed: _busy ? null : () => _decide(family, confirm: false),
            child: const Text("This isn't my child's device"),
          ),
        ],
      ),
    );
  }
}
