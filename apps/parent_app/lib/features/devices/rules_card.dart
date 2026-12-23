import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:fs_core/fs_core.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/providers.dart';

/// Daily limit and downtime for one device. Honest that these are reminders on the child's phone, not locks.
class RulesCard extends ConsumerWidget {
  const RulesCard({super.key, required this.deviceId, required this.state});

  final String deviceId;

  /// SCREEN_TIME_RULES state from the device record.
  final CapabilityState state;

  static const _muted = TextStyle(color: FsColors.muted);

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final rules = ref.watch(rulesProvider(deviceId));
    return FsCard(
      title: 'Screen time',
      child: rules.when(
        loading: () => const Padding(padding: EdgeInsets.all(16), child: FsLoadingView()),
        error: (e, _) => Text(
          e is ApiException ? e.message : "Couldn't load screen-time rules.",
          style: const TextStyle(color: FsColors.danger),
        ),
        data: (r) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (state == CapabilityState.pausedByChild || r.paused) ...[
              const Text(
                'Your child turned reminders off on the phone. You get no limit alerts until they turn them back on.',
                key: Key('rules.paused'),
                style: TextStyle(color: FsColors.warning),
              ),
              const SizedBox(height: 8),
            ],
            Text(
              r.activeLimitMinutes == null
                  ? 'Daily limit: off'
                  : 'Daily limit: ${durationText(r.activeLimitMinutes! * 60)}',
              key: const Key('rules.limitSummary'),
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 4),
            if (r.downtimeEnabled && r.windows.isNotEmpty) ...[
              const Text('Downtime', style: TextStyle(fontWeight: FontWeight.w600)),
              for (final w in r.windows) Text(w.label, style: _muted),
            ] else
              const Text('Downtime: off', key: Key('rules.downtimeSummary')),
            const SizedBox(height: 8),
            const Text(
              "Shown as reminders on your child's phone. Family Safety can't lock apps on a personal phone; "
              'you get an alert when the daily limit is reached (needs app usage).',
              style: _muted,
            ),
            const SizedBox(height: 8),
            Align(
              alignment: Alignment.centerLeft,
              child: OutlinedButton.icon(
                key: const Key('rules.edit'),
                onPressed: () => context.push('/devices/$deviceId/rules'),
                icon: const Icon(Icons.edit_outlined),
                label: const Text('Edit screen time'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
