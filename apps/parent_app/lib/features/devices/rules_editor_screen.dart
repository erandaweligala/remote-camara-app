import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:fs_core/fs_core.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/providers.dart';

/// Edits the daily limit and downtime. Times are local to the child's phone.
class RulesEditorScreen extends ConsumerWidget {
  const RulesEditorScreen({super.key, required this.deviceId});

  final String deviceId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final rules = ref.watch(rulesProvider(deviceId));
    return Scaffold(
      appBar: AppBar(title: const Text('Screen time')),
      body: rules.when(
        loading: () => const FsLoadingView(),
        error: (e, _) => Center(child: Text(e is ApiException ? e.message : "Couldn't load screen-time rules.")),
        data: (r) => _Editor(deviceId: deviceId, initial: r),
      ),
    );
  }
}

class _Editor extends ConsumerStatefulWidget {
  const _Editor({required this.deviceId, required this.initial});

  final String deviceId;
  final DeviceRules initial;

  @override
  ConsumerState<_Editor> createState() => _EditorState();
}

class _EditorState extends ConsumerState<_Editor> {
  static const _step = 15;
  static const _min = 15;
  static const _max = 12 * 60;

  late bool _limitOn = widget.initial.screenTime?.enabled ?? false;
  late int _minutes = widget.initial.screenTime?.dailyLimitMinutes ?? 120;
  late bool _downtimeOn = widget.initial.downtimeEnabled;
  late final List<DowntimeWindow> _windows = [...widget.initial.windows];
  bool _saving = false;

  Future<void> _addWindow() async {
    final added = await showModalBottomSheet<List<DowntimeWindow>>(
      context: context,
      isScrollControlled: true,
      builder: (_) => const _WindowSheet(),
    );
    if (added == null || added.isEmpty) return;
    setState(() {
      for (final w in added) {
        _windows
          ..removeWhere((x) => x.dayOfWeek == w.dayOfWeek && x.start == w.start)
          ..add(w);
      }
      _windows.sort((a, b) => a.dayOfWeek != b.dayOfWeek ? a.dayOfWeek - b.dayOfWeek : a.start - b.start);
      _downtimeOn = true;
    });
  }

  Future<void> _save() async {
    setState(() => _saving = true);
    final api = ref.read(parentApiProvider);
    try {
      await api.setScreenTime(widget.deviceId, enabled: _limitOn, dailyLimitMinutes: _minutes);
      await api.setDowntime(widget.deviceId, enabled: _downtimeOn && _windows.isNotEmpty, windows: _windows);
      ref.invalidate(rulesProvider(widget.deviceId));
      if (mounted) context.pop();
    } on ApiException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    const muted = TextStyle(color: FsColors.muted);
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        const Text(
          "These show as reminders on your child's phone, and your child can see them. Family Safety can't lock "
          'apps on a personal phone. Times are in the phone\'s own time zone.',
          style: muted,
        ),
        const SizedBox(height: 16),
        FsCard(
          title: 'Daily limit',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SwitchListTile(
                key: const Key('rules.limitOn'),
                contentPadding: EdgeInsets.zero,
                title: const Text('Remind after a daily total'),
                value: _limitOn,
                onChanged: (v) => setState(() => _limitOn = v),
              ),
              Row(
                children: [
                  IconButton(
                    key: const Key('rules.limitMinus'),
                    tooltip: 'Less',
                    onPressed: _limitOn && _minutes > _min ? () => setState(() => _minutes -= _step) : null,
                    icon: const Icon(Icons.remove_circle_outline),
                  ),
                  Expanded(
                    child: Text(
                      durationText(_minutes * 60),
                      key: const Key('rules.limitValue'),
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 20, color: _limitOn ? null : FsColors.muted),
                    ),
                  ),
                  IconButton(
                    key: const Key('rules.limitPlus'),
                    tooltip: 'More',
                    onPressed: _limitOn && _minutes < _max ? () => setState(() => _minutes += _step) : null,
                    icon: const Icon(Icons.add_circle_outline),
                  ),
                ],
              ),
              const Text(
                "Counted from the app usage your child's phone reports. Without app usage, your child sees the limit "
                'but there is no progress or alert.',
                style: muted,
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        FsCard(
          title: 'Downtime',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SwitchListTile(
                key: const Key('rules.downtimeOn'),
                contentPadding: EdgeInsets.zero,
                title: const Text('Remind about a break at set times'),
                value: _downtimeOn,
                onChanged: (v) => setState(() => _downtimeOn = v),
              ),
              if (_windows.isEmpty) const Text('No times set.', style: muted),
              for (final (i, w) in _windows.indexed)
                Row(
                  children: [
                    Expanded(child: Text(w.label)),
                    IconButton(
                      key: Key('rules.remove.$i'),
                      tooltip: 'Remove',
                      onPressed: () => setState(() => _windows.removeAt(i)),
                      icon: const Icon(Icons.delete_outline),
                    ),
                  ],
                ),
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  key: const Key('rules.addWindow'),
                  onPressed: _windows.length >= 28 ? null : _addWindow,
                  icon: const Icon(Icons.add),
                  label: const Text('Add times'),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        FilledButton(key: const Key('rules.save'), onPressed: _saving ? null : _save, child: const Text('Save')),
      ],
    );
  }
}

/// Picks days and a time range; one window per chosen day.
class _WindowSheet extends StatefulWidget {
  const _WindowSheet();

  @override
  State<_WindowSheet> createState() => _WindowSheetState();
}

class _WindowSheetState extends State<_WindowSheet> {
  final _days = <int>{1, 2, 3, 4, 7}; // school nights
  TimeOfDay _start = const TimeOfDay(hour: 21, minute: 0);
  TimeOfDay _end = const TimeOfDay(hour: 7, minute: 0);

  int _m(TimeOfDay t) => t.hour * 60 + t.minute;

  Future<void> _pick(bool start) async {
    final t = await showTimePicker(context: context, initialTime: start ? _start : _end);
    if (t != null) setState(() => start ? _start = t : _end = t);
  }

  @override
  Widget build(BuildContext context) {
    final valid = _days.isNotEmpty && _m(_start) != _m(_end);
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text('Downtime', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600)),
            const SizedBox(height: 12),
            Wrap(
              spacing: 6,
              children: [
                for (var d = 1; d <= 7; d++)
                  FilterChip(
                    key: Key('rules.day.$d'),
                    label: Text(weekdayShort[d - 1]),
                    selected: _days.contains(d),
                    onSelected: (on) => setState(() => on ? _days.add(d) : _days.remove(d)),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    key: const Key('rules.start'),
                    onPressed: () => _pick(true),
                    child: Text('From ${timeOfDayText(_m(_start))}'),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: OutlinedButton(
                    key: const Key('rules.end'),
                    onPressed: () => _pick(false),
                    child: Text('Until ${timeOfDayText(_m(_end))}'),
                  ),
                ),
              ],
            ),
            if (_m(_end) < _m(_start))
              const Padding(
                padding: EdgeInsets.only(top: 6),
                child: Text('Ends the next morning.', style: TextStyle(color: FsColors.muted)),
              ),
            const SizedBox(height: 12),
            FilledButton(
              key: const Key('rules.addConfirm'),
              onPressed: valid
                  ? () => Navigator.of(context).pop([
                      for (final d in _days.toList()..sort())
                        DowntimeWindow(dayOfWeek: d, start: _m(_start), end: _m(_end)),
                    ])
                  : null,
              child: const Text('Add'),
            ),
          ],
        ),
      ),
    );
  }
}
