import 'package:fs_core/fs_core.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/rules/rules_controller.dart';
import '../../core/usage/usage_reporter.dart';

/// The daily limit and downtime a parent set, as reminders. Says plainly that nothing is locked.
class ScreenTimeCard extends StatelessWidget {
  const ScreenTimeCard({
    super.key,
    required this.device,
    required this.rules,
    required this.usage,
    required this.sharesUsage,
    required this.background,
    required this.now,
    required this.onRemindersChanged,
  });

  final Device? device;
  final RulesState rules;
  final UsageState usage;
  final bool sharesUsage;
  final bool background;
  final DateTime now;
  final ValueChanged<bool> onRemindersChanged;

  static const _muted = TextStyle(color: FsColors.muted);

  @override
  Widget build(BuildContext context) {
    final active = device?.status == DeviceStatus.active;
    final paused =
        device?.stateOf(Capability.screenTimeRules) == CapabilityState.pausedByChild || (rules.rules?.paused ?? false);
    final r = rules.rules;

    final List<Widget> body;
    if (!active) {
      body = [const Text('Starts once your parent confirms this phone.', style: _muted)];
    } else if (!rules.loaded) {
      body = [const Text('Checking…', style: _muted)];
    } else if (r == null) {
      body = [const Text("Can't load screen-time rules right now.", style: _muted)];
    } else if (!r.hasAnyRule) {
      body = [
        const Text("Your parent hasn't set a daily limit or downtime yet.", key: Key('home.rulesNone'), style: _muted),
      ];
    } else {
      body = [
        if (r.downtimeAt(now) case final w?) ...[
          Container(
            key: const Key('home.downtimeNow'),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: FsColors.blue.withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              children: [
                const Icon(Icons.bedtime_outlined, color: FsColors.blue),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    'Downtime now, until ${timeOfDayText(w.end)}. Your parent asked for a break from the phone.',
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
        ],
        if (r.activeLimitMinutes case final limit?) ..._limit(limit),
        if (r.downtimeEnabled && r.windows.isNotEmpty) ...[
          const SizedBox(height: 8),
          const Text('Downtime', style: TextStyle(fontWeight: FontWeight.w600)),
          for (final w in r.windows) Text(w.label, style: _muted),
        ],
      ];
    }

    final footer = [
      "These are reminders from your parent. Family Safety can't lock apps on this phone.",
      if (paused)
        'Reminders are off. Your parent sees that you turned them off and gets no limit alerts.'
      else if (!background)
        'Turn on background check-ins above to get reminder notifications while this app is closed.',
      if (rules.offline) 'Showing the last rules received; no connection right now.',
    ].join(' ');

    return FsCard(
      title: 'Screen time',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Icon(Icons.timer_outlined, color: FsColors.blue),
              const SizedBox(width: 12),
              const Expanded(
                child: Text('Reminders', style: TextStyle(fontWeight: FontWeight.w600)),
              ),
              Switch(
                key: const Key('home.shareRules'),
                value: !paused,
                onChanged: !active || rules.busy ? null : onRemindersChanged,
              ),
            ],
          ),
          ...body,
          const SizedBox(height: 8),
          Text(footer, key: const Key('home.rulesFooter'), style: _muted),
        ],
      ),
    );
  }

  List<Widget> _limit(int limitMinutes) {
    final limitSeconds = limitMinutes * 60;
    final known = sharesUsage && usage.access == true && usage.lastSentAt != null;
    final used = usage.todaySeconds;
    return [
      Text(
        'Daily limit: ${durationText(limitSeconds)}',
        key: const Key('home.limit'),
        style: const TextStyle(fontWeight: FontWeight.w600),
      ),
      const SizedBox(height: 6),
      if (known) ...[
        LinearProgressIndicator(
          value: (used / limitSeconds).clamp(0.0, 1.0),
          color: used >= limitSeconds ? FsColors.warning : FsColors.blue,
          minHeight: 6,
          borderRadius: BorderRadius.circular(3),
        ),
        const SizedBox(height: 4),
        Text(
          used >= limitSeconds
              ? "Today's limit reached (${durationText(used)} used)."
              : '${durationText(limitSeconds - used)} left today.',
          key: const Key('home.limitLeft'),
        ),
      ] else
        Text(
          sharesUsage
              ? 'Your time today shows here once Usage access is on.'
              : 'Keep an eye on your own screen time in Android settings (Digital Wellbeing).',
          key: const Key('home.limitLeft'),
          style: _muted,
        ),
    ];
  }
}
