/// Screen-time rules a parent sets for one device (spec §5.3). They are shown and reminded on the child's phone;
/// an ordinary app cannot lock other apps, so nothing here is presented as enforced.
library;

/// Minutes since local midnight, e.g. 21:00 → 1260.
typedef MinuteOfDay = int;

MinuteOfDay parseTimeOfDay(String s) {
  final p = s.split(':');
  return int.parse(p[0]) * 60 + int.parse(p[1]);
}

/// "21:00".
String timeOfDayText(MinuteOfDay m) => '${(m ~/ 60).toString().padLeft(2, '0')}:${(m % 60).toString().padLeft(2, '0')}';

const weekdayNames = ['Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday'];
const weekdayShort = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];

/// One downtime window starting on [dayOfWeek] (ISO, 1 = Monday) in the phone's local time. An [end] before
/// [start] runs past midnight into the next day.
class DowntimeWindow {
  const DowntimeWindow({required this.dayOfWeek, required this.start, required this.end});

  factory DowntimeWindow.fromJson(Map<String, dynamic> json) => DowntimeWindow(
    dayOfWeek: (json['dayOfWeek'] as num).toInt(),
    start: parseTimeOfDay(json['start'] as String),
    end: parseTimeOfDay(json['end'] as String),
  );

  final int dayOfWeek;
  final MinuteOfDay start;
  final MinuteOfDay end;

  bool get overnight => end < start;

  Map<String, dynamic> toJson() => {'dayOfWeek': dayOfWeek, 'start': timeOfDayText(start), 'end': timeOfDayText(end)};

  /// Whether [local] (a time on the child's phone) falls inside this window.
  bool contains(DateTime local) {
    final m = local.hour * 60 + local.minute;
    final w = local.weekday;
    if (w == dayOfWeek && m >= start && (overnight || m < end)) return true;
    return overnight && w == dayOfWeek % 7 + 1 && m < end;
  }

  /// When the current occurrence that contains [local] ends.
  DateTime endAfter(DateTime local) {
    final today = DateTime(local.year, local.month, local.day);
    final sameDay = local.weekday == dayOfWeek && !(overnight && local.hour * 60 + local.minute < end);
    final endDay = overnight && sameDay ? today.add(const Duration(days: 1)) : today;
    return DateTime(endDay.year, endDay.month, endDay.day, end ~/ 60, end % 60);
  }

  /// "Mon 21:00 – 07:00 (next day)".
  String get label =>
      '${weekdayShort[dayOfWeek - 1]} ${timeOfDayText(start)} – ${timeOfDayText(end)}${overnight ? ' (next day)' : ''}';

  @override
  bool operator ==(Object other) =>
      other is DowntimeWindow && other.dayOfWeek == dayOfWeek && other.start == start && other.end == end;

  @override
  int get hashCode => Object.hash(dayOfWeek, start, end);
}

class ScreenTimeLimit {
  const ScreenTimeLimit({required this.enabled, required this.dailyLimitMinutes});

  factory ScreenTimeLimit.fromJson(Map<String, dynamic> json) =>
      ScreenTimeLimit(enabled: json['enabled'] as bool, dailyLimitMinutes: (json['dailyLimitMinutes'] as num).toInt());

  final bool enabled;
  final int dailyLimitMinutes;

  Map<String, dynamic> toJson() => {'enabled': enabled, 'dailyLimitMinutes': dailyLimitMinutes};
}

class DeviceRules {
  const DeviceRules({
    required this.deviceId,
    this.timezone,
    this.paused = false,
    this.screenTime,
    this.downtimeEnabled = false,
    this.windows = const [],
    required this.version,
  });

  factory DeviceRules.fromJson(Map<String, dynamic> json) {
    final dt = json['downtime'] as Map<String, dynamic>?;
    final st = json['screenTime'] as Map<String, dynamic>?;
    return DeviceRules(
      deviceId: json['deviceId'] as String,
      timezone: json['timezone'] as String?,
      paused: json['paused'] as bool? ?? false,
      screenTime: st == null ? null : ScreenTimeLimit.fromJson(st),
      downtimeEnabled: dt?['enabled'] as bool? ?? false,
      windows: [
        for (final w in (dt?['windows'] as List<dynamic>? ?? const []))
          DowntimeWindow.fromJson(w as Map<String, dynamic>),
      ],
      version: json['version'] as String? ?? '',
    );
  }

  final String deviceId;
  final String? timezone;

  /// The child turned reminders off on the phone.
  final bool paused;
  final ScreenTimeLimit? screenTime;
  final bool downtimeEnabled;
  final List<DowntimeWindow> windows;
  final String version;

  /// Daily limit in minutes when one is switched on.
  int? get activeLimitMinutes => screenTime?.enabled == true ? screenTime!.dailyLimitMinutes : null;

  bool get hasAnyRule => activeLimitMinutes != null || (downtimeEnabled && windows.isNotEmpty);

  /// The downtime window that [local] falls in, if downtime is on.
  DowntimeWindow? downtimeAt(DateTime local) {
    if (!downtimeEnabled) return null;
    for (final w in windows) {
      if (w.contains(local)) return w;
    }
    return null;
  }

  Map<String, dynamic> toJson() => {
    'deviceId': deviceId,
    'timezone': ?timezone,
    'paused': paused,
    if (screenTime != null) 'screenTime': screenTime!.toJson(),
    'downtime': {
      'enabled': downtimeEnabled,
      'windows': [for (final w in windows) w.toJson()],
    },
    'version': version,
  };
}
