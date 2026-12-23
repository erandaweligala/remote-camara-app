import 'dart:async';

import 'package:clock/clock.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:fs_core/fs_core.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/child_session.dart';
import '../../core/providers.dart';
import '../../core/background/background_reporting.dart';
import '../../core/status_reporter.dart';
import '../../core/rules/rules_controller.dart';
import '../../core/usage/usage_reporter.dart';
import 'screen_time_card.dart';

/// Child home: link status, what is (and is not) being shared, and the unlink control.
class HomeScreen extends ConsumerStatefulWidget {
  const HomeScreen({super.key, this.pendingPollInterval = const Duration(seconds: 5)});

  final Duration pendingPollInterval;

  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends ConsumerState<HomeScreen> {
  Timer? _poll;
  late final AppLifecycleListener _lifecycle;
  bool _foreground = true;

  @override
  void initState() {
    super.initState();
    // Status is only sent while the app is on screen; leaving the app stops it.
    _lifecycle = AppLifecycleListener(
      onStateChange: (s) => setState(() => _foreground = s == AppLifecycleState.resumed),
    );
  }

  @override
  void dispose() {
    _poll?.cancel();
    _lifecycle.dispose();
    super.dispose();
  }

  /// Reports only for a confirmed device, while visible, and while the child has not paused sharing.
  void _syncReporter(Device? device) {
    final shouldReport =
        _foreground &&
        device?.status == DeviceStatus.active &&
        device?.stateOf(Capability.deviceStatus) != null &&
        device?.stateOf(Capability.deviceStatus) != CapabilityState.pausedByChild;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final reporter = ref.read(statusReporterProvider.notifier);
      if (shouldReport) {
        reporter.start();
      } else {
        reporter.stop();
      }
    });
  }

  /// Usage totals are sent while the app is open, the phone is confirmed, the child agreed and has not paused.
  void _syncUsage(PairedDevice? session, Device? device) {
    final state = device?.stateOf(Capability.appUsage);
    final shouldRun =
        _foreground &&
        session != null &&
        session.capabilities.contains(Capability.appUsage) &&
        device?.status == DeviceStatus.active &&
        state != CapabilityState.pausedByChild;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final usage = ref.read(usageReporterProvider.notifier);
      if (shouldRun) {
        usage.start(); // also re-checks Usage Access when the child comes back from Android settings
      } else {
        usage.stop();
      }
    });
  }

  /// Rules are shown while the app is open on a confirmed phone that was paired with screen-time rules.
  void _syncRules(PairedDevice? session, Device? device) {
    final shouldRun =
        _foreground &&
        session != null &&
        session.capabilities.contains(Capability.screenTimeRules) &&
        device?.status == DeviceStatus.active;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final rules = ref.read(rulesControllerProvider.notifier);
      if (shouldRun) {
        rules.start();
      } else {
        rules.stop();
      }
    });
  }

  Future<void> _setReminders(bool on) async {
    try {
      await ref.read(rulesControllerProvider.notifier).setReminders(on: on);
    } on ApiException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    }
  }

  Future<void> _setUsageSharing(bool share) async {
    try {
      await ref.read(usageReporterProvider.notifier).setSharing(share: share);
    } on ApiException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    }
  }

  String? _reconciledFor;

  /// Once per device update: keep background sharing on the phone in line with the server and permissions.
  void _reconcileBackground(Device? device) {
    if (device == null) return;
    final key = '${device.status}/${device.backgroundReporting}/${device.stateOf(Capability.deviceStatus)}';
    if (key == _reconciledFor) return;
    _reconciledFor = key;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(ref.read(backgroundReportingProvider.notifier).reconcile(device));
    });
  }

  Future<void> _setBackground(bool on) async {
    final notifier = ref.read(backgroundReportingProvider.notifier);
    try {
      if (!on) {
        await notifier.disable();
        return;
      }
      final result = await notifier.enable();
      if (result == EnableResult.permissionDenied && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Notifications are needed so this phone always shows when it is sharing. '
              'Background sharing stays off.',
            ),
          ),
        );
      }
    } on ApiException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    }
  }

  Future<void> _setSharing(bool share) async {
    try {
      await ref.read(statusReporterProvider.notifier).setSharing(share: share);
    } on ApiException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    }
  }

  /// Polls only while waiting for the parent to confirm.
  void _syncPolling(Device? device) {
    final pending = device?.status == DeviceStatus.pendingConfirmation;
    if (pending && _poll == null) {
      _poll = Timer.periodic(widget.pendingPollInterval, (_) => ref.invalidate(selfDeviceProvider));
    } else if (!pending && _poll != null) {
      _poll!.cancel();
      _poll = null;
    }
  }

  Future<void> _unlink(PairedDevice session) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Unlink this phone?'),
        content: Text(
          '${session.familyName} will no longer be linked to this phone. '
          'Your parent will see that it was unlinked.',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          TextButton(
            key: const Key('home.unlink.confirm'),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Unlink'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await ref.read(childSessionProvider.notifier).unlink();
    } on ApiException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    }
  }

  @override
  Widget build(BuildContext context) {
    final session = ref.watch(childSessionProvider).value;
    final device = ref.watch(selfDeviceProvider);
    _syncPolling(device.value);
    _syncReporter(device.value);
    _reconcileBackground(device.value);
    final background = ref.watch(backgroundReportingProvider).value ?? false;
    final reporter = ref.watch(statusReporterProvider);
    final usage = ref.watch(usageReporterProvider);
    _syncUsage(session, device.value);
    final rules = ref.watch(rulesControllerProvider);
    _syncRules(session, device.value);
    if (session == null) return const Scaffold(body: FsLoadingView());

    final status = device.value?.status;
    final pending = status == DeviceStatus.pendingConfirmation;
    final ({String label, Color color}) pill = switch (device) {
      AsyncError() => (label: 'Offline', color: FsColors.danger),
      _ when pending => (label: 'Waiting for parent', color: FsColors.warning),
      _ when status == DeviceStatus.active => (label: 'Linked', color: FsColors.success),
      _ => (label: 'Checking…', color: FsColors.muted),
    };

    return Scaffold(
      body: RefreshIndicator(
        onRefresh: () => ref.refresh(selfDeviceProvider.future),
        child: ListView(
          padding: EdgeInsets.zero,
          children: [
            FsBlueHeader(
              title: 'Family Safety',
              subtitle: 'Linked to ${session.familyName}',
              child: FsStatusPill(label: pill.label, color: pill.color, onDark: true),
            ),
            Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (pending) ...[
                    const FsCard(
                      child: Row(
                        children: [
                          SizedBox.square(dimension: 20, child: CircularProgressIndicator(strokeWidth: 2)),
                          SizedBox(width: 12),
                          Expanded(child: Text('Ask your parent to confirm this phone in their app.')),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),
                  ],
                  if (device is AsyncError)
                    const Padding(
                      padding: EdgeInsets.only(bottom: 16),
                      child: FsCard(child: Text("Can't reach Family Safety right now. Pull down to try again.")),
                    ),
                  _SharedCard(
                    session: session,
                    device: device.value,
                    reporter: reporter,
                    background: background,
                    onShareChanged: _setSharing,
                    onBackgroundChanged: _setBackground,
                  ),
                  if (session.capabilities.contains(Capability.appUsage)) ...[
                    const SizedBox(height: 16),
                    _UsageCard(
                      device: device.value,
                      usage: usage,
                      onShareChanged: _setUsageSharing,
                      onOpenSettings: () => ref.read(usageReporterProvider.notifier).openSettings(),
                    ),
                  ],
                  if (session.capabilities.contains(Capability.screenTimeRules)) ...[
                    const SizedBox(height: 16),
                    ScreenTimeCard(
                      device: device.value,
                      rules: rules,
                      usage: usage,
                      sharesUsage: session.capabilities.contains(Capability.appUsage),
                      background: background,
                      now: clock.now(),
                      onRemindersChanged: _setReminders,
                    ),
                  ],
                  const SizedBox(height: 16),
                  FsCard(
                    title: 'Privacy and control',
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        const Text('You can unlink this phone from your family at any time.'),
                        const SizedBox(height: 12),
                        OutlinedButton.icon(
                          key: const Key('home.unlink'),
                          onPressed: () => _unlink(session),
                          style: OutlinedButton.styleFrom(foregroundColor: FsColors.danger),
                          icon: const Icon(Icons.link_off),
                          label: const Text('Unlink this phone'),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Exactly what the parent can see from this phone right now, with the child's own on/off control.
class _SharedCard extends StatelessWidget {
  const _SharedCard({
    required this.session,
    required this.device,
    required this.reporter,
    required this.background,
    required this.onShareChanged,
    required this.onBackgroundChanged,
  });

  final PairedDevice session;
  final Device? device;
  final ReporterState reporter;
  final bool background;
  final ValueChanged<bool> onShareChanged;
  final ValueChanged<bool> onBackgroundChanged;

  @override
  Widget build(BuildContext context) {
    final statusState = reporter.status?.stateOf(Capability.deviceStatus) ?? device?.stateOf(Capability.deviceStatus);
    final asked = statusState != null || session.capabilities.contains(Capability.deviceStatus);
    final active = device?.status == DeviceStatus.active;
    final paused = statusState == CapabilityState.pausedByChild;
    final others = session.capabilities
        .where((c) => c != Capability.deviceStatus && c != Capability.appUsage && c != Capability.screenTimeRules)
        .toList();
    final reading = reporter.lastReading;

    final String detail;
    if (!active) {
      detail = 'Starts once your parent confirms this phone.';
    } else if (paused) {
      detail = 'Paused. Your parent sees that you paused it, but not your battery or network.';
    } else if (reporter.failed) {
      detail = "Couldn't send just now. Trying again.";
    } else if (reading != null && reporter.lastSentAt != null) {
      detail =
          'Sent ${timeAgo(reporter.lastSentAt!)}: ${reading.batteryPercent}%'
          '${reading.charging ? ' charging' : ''} · ${reading.networkType.label}';
    } else {
      detail = 'Sending…';
    }

    return FsCard(
      title: 'What your parent can see',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (asked) ...[
            Row(
              children: [
                const Icon(Icons.battery_std, color: FsColors.blue),
                const SizedBox(width: 12),
                const Expanded(
                  child: Text('Device status', style: TextStyle(fontWeight: FontWeight.w600)),
                ),
                Switch(
                  key: const Key('home.shareStatus'),
                  value: !paused,
                  onChanged: !active || reporter.busy ? null : onShareChanged,
                ),
              ],
            ),
            const Text('Battery level and network type, about once a minute while this app is open.'),
            const SizedBox(height: 4),
            Text(
              detail,
              key: const Key('home.statusDetail'),
              style: const TextStyle(color: FsColors.muted),
            ),
            if (active && !paused) ...[
              const SizedBox(height: 12),
              Row(
                children: [
                  const Icon(Icons.notifications_active_outlined, color: FsColors.blue),
                  const SizedBox(width: 12),
                  const Expanded(child: Text('Also share when the app is closed')),
                  Switch(
                    key: const Key('home.shareBackground'),
                    value: background,
                    onChanged: reporter.busy ? null : onBackgroundChanged,
                  ),
                ],
              ),
              Text(
                background
                    ? 'On. About every 15 minutes. A notification stays on this phone while this is on.'
                    : 'Off. Your parent only sees status while this app is open.',
                key: const Key('home.backgroundDetail'),
                style: const TextStyle(color: FsColors.muted),
              ),
            ],
            const Divider(height: 24),
          ],
          const Row(
            children: [
              Icon(Icons.visibility_off_outlined, color: FsColors.success),
              SizedBox(width: 12),
              Expanded(child: Text('No camera, microphone, screen or location is in use.')),
            ],
          ),
          if (others.isNotEmpty) ...[
            const SizedBox(height: 12),
            const Text('Also asked for, not switched on yet:', style: TextStyle(fontWeight: FontWeight.w600)),
            for (final c in others)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Row(
                  children: [
                    Expanded(child: Text(c.label)),
                    const CapabilityStateChip(state: CapabilityState.unsupported),
                  ],
                ),
              ),
            const Text('Each one will ask for your permission first.', style: TextStyle(color: FsColors.muted)),
          ],
        ],
      ),
    );
  }
}

/// App usage: why Usage Access is needed, the way to Android settings, and exactly what is sent.
class _UsageCard extends StatelessWidget {
  const _UsageCard({
    required this.device,
    required this.usage,
    required this.onShareChanged,
    required this.onOpenSettings,
  });

  final Device? device;
  final UsageState usage;
  final ValueChanged<bool> onShareChanged;
  final VoidCallback onOpenSettings;

  @override
  Widget build(BuildContext context) {
    final active = device?.status == DeviceStatus.active;
    final paused = device?.stateOf(Capability.appUsage) == CapabilityState.pausedByChild;
    final muted = const TextStyle(color: FsColors.muted);

    final List<Widget> body;
    if (!active) {
      body = [Text('Starts once your parent confirms this phone.', style: muted)];
    } else if (paused) {
      body = [
        Text(
          'Paused. Your parent sees that you paused it, but not your app times.',
          key: const Key('home.usageDetail'),
          style: muted,
        ),
      ];
    } else if (usage.access == false) {
      body = [
        const Text(
          'Your parent asked to see how long you use each app each day. '
          'Android needs you to allow "Usage access" for Family Safety first.',
        ),
        const SizedBox(height: 8),
        const _Bullet('Only a daily total per app is sent.'),
        const _Bullet('Not what you do inside apps: no messages, photos or websites.'),
        const _Bullet('You can turn it off here or in Android settings at any time.'),
        const SizedBox(height: 12),
        FilledButton.icon(
          key: const Key('home.usageGrant'),
          onPressed: onOpenSettings,
          icon: const Icon(Icons.settings_outlined),
          label: const Text('Open Usage access settings'),
        ),
        const SizedBox(height: 4),
        Text('Find Family Safety Child in the list and switch it on, then come back.', style: muted),
      ];
    } else if (usage.access == null) {
      body = [Text('Checking…', style: muted)];
    } else {
      body = [
        Text(
          'Today so far: ${durationText(usage.todaySeconds)}',
          key: const Key('home.usageToday'),
          style: const TextStyle(fontWeight: FontWeight.w600),
        ),
        const SizedBox(height: 8),
        for (final a in usage.today.take(5))
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 2),
            child: Row(
              children: [
                Expanded(child: Text(a.label, overflow: TextOverflow.ellipsis)),
                Text(durationText(a.foregroundSeconds), style: muted),
              ],
            ),
          ),
        if (usage.today.length > 5) Text('and ${usage.today.length - 5} more', style: muted),
        const SizedBox(height: 8),
        Text(
          usage.failed
              ? "Couldn't send just now. Trying again."
              : usage.lastSentAt == null
              ? 'Sending…'
              : 'Sent ${timeAgo(usage.lastSentAt!)}. Only these daily totals are sent, about every 15 minutes '
                    'while this app is open.',
          key: const Key('home.usageDetail'),
          style: muted,
        ),
      ];
    }

    return FsCard(
      title: 'App usage',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Icon(Icons.apps, color: FsColors.blue),
              const SizedBox(width: 12),
              const Expanded(
                child: Text('Time in each app', style: TextStyle(fontWeight: FontWeight.w600)),
              ),
              Switch(
                key: const Key('home.shareUsage'),
                value: !paused,
                onChanged: !active || usage.busy ? null : onShareChanged,
              ),
            ],
          ),
          ...body,
        ],
      ),
    );
  }
}

class _Bullet extends StatelessWidget {
  const _Bullet(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 2),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text('•  '),
        Expanded(child: Text(text)),
      ],
    ),
  );
}
