import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:fs_core/fs_core.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/providers.dart';

/// Daily app usage reported by the child's phone: a 7-day chart and the apps for the selected day.
/// Honest about missing permission, pauses and days with no report.
class UsageCard extends ConsumerStatefulWidget {
  const UsageCard({super.key, required this.deviceId, required this.state, this.limitMinutes});

  final String deviceId;

  /// Daily limit set by the parent, drawn on the chart.
  final int? limitMinutes;

  /// APP_USAGE state from the device record.
  final CapabilityState state;

  @override
  ConsumerState<UsageCard> createState() => _UsageCardState();
}

class _UsageCardState extends ConsumerState<UsageCard> {
  DateTime? _selected;
  bool _showAll = false;

  static const _muted = TextStyle(color: FsColors.muted);

  @override
  Widget build(BuildContext context) {
    final Widget body = switch (widget.state) {
      CapabilityState.permissionRequired => const Text(
        'Waiting for your child to allow "Usage access" on the phone. Nothing is collected until then.',
        key: Key('usage.permissionRequired'),
        style: _muted,
      ),
      CapabilityState.pausedByChild => const Text(
        'Your child paused sharing app usage on the phone.',
        key: Key('usage.paused'),
        style: _muted,
      ),
      _ =>
        ref
            .watch(usageProvider(widget.deviceId))
            .when(
              loading: () => const Padding(padding: EdgeInsets.all(16), child: FsLoadingView()),
              error: (e, _) => Text(
                e is ApiException ? e.message : "Couldn't load app usage.",
                style: const TextStyle(color: FsColors.danger),
              ),
              data: _summary,
            ),
    };
    return FsCard(title: 'App usage', child: body);
  }

  Widget _summary(UsageSummary s) {
    if (s.days.isEmpty) {
      return const Text(
        'No app usage received yet. It is sent while the Family Safety app is open on the phone, or with '
        'background check-ins if your child turned them on.',
        key: Key('usage.empty'),
        style: _muted,
      );
    }
    final selected = _selected ?? s.to;
    final day = s.dayOf(selected);
    final apps = day?.apps ?? const <AppUsage>[];
    final shown = _showAll ? apps : apps.take(8).toList();
    final isToday = selected == s.to;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (widget.limitMinutes case final limit?)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Text(
              'Daily limit ${durationText(limit * 60)}; days over it are marked.',
              key: const Key('usage.limit'),
              style: _muted,
            ),
          ),
        _WeekChart(
          limitSeconds: widget.limitMinutes == null ? null : widget.limitMinutes! * 60,
          summary: s,
          selected: selected,
          onSelect: (d) => setState(() {
            _selected = d;
            _showAll = false;
          }),
        ),
        const SizedBox(height: 12),
        Text(
          day == null
              ? '${_dayName(selected, s.to)}: no report from the phone'
              : '${_dayName(selected, s.to)}${isToday ? ' so far' : ''}: ${durationText(day.totalSeconds)}',
          key: const Key('usage.dayTotal'),
          style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 16),
        ),
        const SizedBox(height: 4),
        for (final a in shown)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Row(
              children: [
                Expanded(child: Text(a.label, overflow: TextOverflow.ellipsis)),
                const SizedBox(width: 8),
                Text(durationText(a.foregroundSeconds), style: _muted),
              ],
            ),
          ),
        if (apps.length > shown.length)
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton(
              key: const Key('usage.showAll'),
              onPressed: () => setState(() => _showAll = true),
              child: Text('Show all ${apps.length} apps'),
            ),
          ),
        const SizedBox(height: 8),
        Text(
          [
            if (s.lastUploadedAt != null) 'Updated ${timeAgo(s.lastUploadedAt!)}.',
            'Time in the foreground as Android reports it; it can differ slightly from the phone\'s own '
                'screen-time view.',
          ].join(' '),
          key: const Key('usage.footer'),
          style: _muted,
        ),
      ],
    );
  }

  static String _dayName(DateTime d, DateTime today) {
    if (d == today) return 'Today';
    if (d == DateTime(today.year, today.month, today.day - 1)) return 'Yesterday';
    const names = ['Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday'];
    return names[d.weekday - 1];
  }
}

/// One bar per day; days without a report are drawn as an outline, not as zero.
class _WeekChart extends StatelessWidget {
  const _WeekChart({required this.summary, required this.selected, required this.onSelect, this.limitSeconds});

  final int? limitSeconds;

  final UsageSummary summary;
  final DateTime selected;
  final ValueChanged<DateTime> onSelect;

  static const _height = 96.0;

  @override
  Widget build(BuildContext context) {
    final dates = summary.dates;
    final max = summary.days.fold<int>(0, (m, d) => d.totalSeconds > m ? d.totalSeconds : m);
    return Semantics(
      label: 'Daily app usage chart',
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          for (final date in dates)
            Expanded(
              child: _Bar(
                key: Key('usage.bar.${isoDate(date)}'),
                date: date,
                seconds: summary.dayOf(date)?.totalSeconds,
                max: max,
                selected: date == selected,
                over: limitSeconds != null && (summary.dayOf(date)?.totalSeconds ?? 0) >= limitSeconds!,
                onTap: () => onSelect(date),
              ),
            ),
        ],
      ),
    );
  }
}

class _Bar extends StatelessWidget {
  const _Bar({
    super.key,
    required this.date,
    required this.seconds,
    required this.max,
    required this.selected,
    required this.onTap,
    this.over = false,
  });

  final bool over;

  final DateTime date;
  final int? seconds;
  final int max;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    const letters = ['M', 'T', 'W', 'T', 'F', 'S', 'S'];
    final known = seconds != null;
    final fraction = !known || max == 0 ? 0.0 : seconds! / max;
    final base = over ? FsColors.warning : FsColors.blue;
    final color = selected ? base : base.withValues(alpha: 0.45);
    return Semantics(
      button: true,
      selected: selected,
      label: '${isoDate(date)}: ${known ? durationText(seconds!) : 'no report'}${over ? ', over the limit' : ''}',
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(8),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox(
                height: _WeekChart._height,
                child: Align(
                  alignment: Alignment.bottomCenter,
                  child: known
                      ? FractionallySizedBox(
                          heightFactor: fraction < 0.04 ? 0.04 : fraction,
                          widthFactor: 1,
                          child: DecoratedBox(
                            decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(4)),
                          ),
                        )
                      : Container(
                          height: 8,
                          decoration: BoxDecoration(
                            border: Border.all(color: FsColors.muted),
                            borderRadius: BorderRadius.circular(4),
                          ),
                        ),
                ),
              ),
              const SizedBox(height: 4),
              Text(
                letters[date.weekday - 1],
                style: TextStyle(
                  fontWeight: selected ? FontWeight.w700 : FontWeight.w400,
                  color: selected ? FsColors.blue : FsColors.muted,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
