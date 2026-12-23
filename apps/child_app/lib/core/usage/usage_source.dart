import 'package:fs_core/fs_core.dart';
import 'package:fs_usage_stats/fs_usage_stats.dart';

/// Where app usage comes from: Android's UsageStatsManager, only after the child allowed Usage Access.
abstract interface class UsageSource {
  Future<bool> hasAccess();

  /// Opens Android's Usage Access settings screen; only the child can switch access on there.
  Future<void> openSettings();

  /// IANA time zone of the phone; usage dates are local to it.
  Future<String> timeZone();

  /// Foreground time per user-facing app in a period, largest first. Throws [UsageAccessMissing].
  Future<List<AppUsage>> usageBetween(DateTime start, DateTime end);
}

class PlatformUsageSource implements UsageSource {
  const PlatformUsageSource([this._stats = const FsUsageStats()]);

  final FsUsageStats _stats;

  @override
  Future<bool> hasAccess() => _stats.hasAccess();

  @override
  Future<void> openSettings() => _stats.openSettings();

  @override
  Future<String> timeZone() => _stats.timeZone();

  @override
  Future<List<AppUsage>> usageBetween(DateTime start, DateTime end) async => [
    for (final e in await _stats.usageBetween(start, end))
      AppUsage(packageName: e.packageName, label: e.label, foregroundSeconds: e.foregroundSeconds),
  ];
}
