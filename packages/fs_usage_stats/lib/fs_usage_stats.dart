import 'package:flutter/services.dart';

/// Time one app spent in the foreground in a period, as Android reported it.
class AppUsageEntry {
  const AppUsageEntry({required this.packageName, required this.label, required this.foregroundSeconds});

  final String packageName;
  final String label;
  final int foregroundSeconds;
}

/// Thrown when Usage Access is not granted (the child has to allow it in Android settings).
class UsageAccessMissing implements Exception {
  const UsageAccessMissing();

  @override
  String toString() => 'Usage Access is not granted';
}

/// Bridge to Android's UsageStatsManager. Android only; other platforms report no access.
class FsUsageStats {
  const FsUsageStats([this._channel = const MethodChannel('fs_usage_stats')]);

  final MethodChannel _channel;

  /// Whether the child has granted Usage Access to this app.
  Future<bool> hasAccess() async {
    try {
      return await _channel.invokeMethod<bool>('hasAccess') ?? false;
    } on MissingPluginException {
      return false;
    }
  }

  /// The phone's IANA time zone (for example `Asia/Colombo`); usage days are local to it.
  Future<String> timeZone() async {
    try {
      return await _channel.invokeMethod<String>('timeZone') ?? 'UTC';
    } on MissingPluginException {
      return 'UTC';
    }
  }

  /// Opens Android's Usage Access settings screen, where only the child can grant access.
  Future<void> openSettings() => _channel.invokeMethod<void>('openSettings');

  /// Foreground time per user-facing app between [start] and [end] (clipped to now), largest first.
  Future<List<AppUsageEntry>> usageBetween(DateTime start, DateTime end) async {
    try {
      final rows = await _channel.invokeListMethod<Map<Object?, Object?>>('usageBetween', {
        'startMillis': start.millisecondsSinceEpoch,
        'endMillis': end.millisecondsSinceEpoch,
      });
      return [
        for (final r in rows ?? const <Map<Object?, Object?>>[])
          AppUsageEntry(
            packageName: r['packageName']! as String,
            label: r['label']! as String,
            foregroundSeconds: (r['foregroundSeconds']! as num).toInt(),
          ),
      ];
    } on PlatformException catch (e) {
      if (e.code == 'NO_ACCESS') throw const UsageAccessMissing();
      rethrow;
    }
  }
}
