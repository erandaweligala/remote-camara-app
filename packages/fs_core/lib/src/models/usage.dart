import 'capability.dart';

/// Local calendar date as `yyyy-mm-dd` (usage days are local to the child's phone).
String isoDate(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

/// Parses `yyyy-mm-dd` into a local midnight [DateTime].
DateTime parseIsoDate(String s) {
  final p = s.split('-').map(int.parse).toList();
  return DateTime(p[0], p[1], p[2]);
}

/// "2 h 5 min", "45 min", "under 1 min".
String durationText(int seconds) {
  if (seconds < 60) return 'under 1 min';
  final h = seconds ~/ 3600;
  final m = (seconds % 3600) ~/ 60;
  if (h == 0) return '$m min';
  return m == 0 ? '$h h' : '$h h $m min';
}

/// Foreground time of one app on one day, as Android reported it on the child's phone.
class AppUsage {
  const AppUsage({required this.packageName, required this.label, required this.foregroundSeconds});

  factory AppUsage.fromJson(Map<String, dynamic> json) => AppUsage(
    packageName: json['packageName'] as String,
    label: json['label'] as String? ?? json['packageName'] as String,
    foregroundSeconds: (json['foregroundSeconds'] as num).toInt(),
  );

  final String packageName;
  final String label;
  final int foregroundSeconds;

  Map<String, dynamic> toJson() => {'packageName': packageName, 'label': label, 'foregroundSeconds': foregroundSeconds};
}

class UsageDay {
  const UsageDay({required this.date, required this.totalSeconds, required this.apps});

  factory UsageDay.fromJson(Map<String, dynamic> json) => UsageDay(
    date: parseIsoDate(json['date'] as String),
    totalSeconds: (json['totalSeconds'] as num).toInt(),
    apps: [for (final a in json['apps'] as List? ?? const []) AppUsage.fromJson(a as Map<String, dynamic>)],
  );

  final DateTime date;
  final int totalSeconds;

  /// Largest first.
  final List<AppUsage> apps;
}

/// Daily usage for a range. Days with no summary are missing (unknown), not zero.
class UsageSummary {
  const UsageSummary({
    required this.deviceId,
    required this.state,
    required this.from,
    required this.to,
    required this.days,
    this.timezone,
    this.lastUploadedAt,
  });

  factory UsageSummary.fromJson(Map<String, dynamic> json) => UsageSummary(
    deviceId: json['deviceId'] as String,
    state: CapabilityState.fromWire(json['state']),
    timezone: json['timezone'] as String?,
    from: parseIsoDate(json['from'] as String),
    to: parseIsoDate(json['to'] as String),
    lastUploadedAt: json['lastUploadedAt'] == null ? null : DateTime.parse(json['lastUploadedAt'] as String),
    days: [for (final d in json['days'] as List? ?? const []) UsageDay.fromJson(d as Map<String, dynamic>)],
  );

  final String deviceId;
  final CapabilityState state;
  final String? timezone;
  final DateTime from;
  final DateTime to;
  final DateTime? lastUploadedAt;
  final List<UsageDay> days;

  UsageDay? dayOf(DateTime date) {
    for (final d in days) {
      if (d.date.year == date.year && d.date.month == date.month && d.date.day == date.day) return d;
    }
    return null;
  }

  /// Every date in the range, oldest first.
  List<DateTime> get dates => [for (var d = from; !d.isAfter(to); d = DateTime(d.year, d.month, d.day + 1)) d];
}
