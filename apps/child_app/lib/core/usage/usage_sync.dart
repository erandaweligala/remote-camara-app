import 'package:clock/clock.dart';
import 'package:fs_core/fs_core.dart';
import 'package:fs_usage_stats/fs_usage_stats.dart' show UsageAccessMissing;

import '../child_session.dart';
import '../device_api.dart';
import 'usage_source.dart';

enum UsageSyncOutcome { sent, notAsked, noAccess, paused, unlinked, failed }

class UsageSyncResult {
  const UsageSyncResult(this.outcome, {this.today = const []});

  final UsageSyncOutcome outcome;

  /// Exactly what was sent for today (shown to the child).
  final List<AppUsage> today;
}

/// What the phone last told the server about Usage Access, so a change is reported once.
const usageAccessReportedKey = 'child.usageAccessReported';

/// Reads yesterday's and today's per-app totals on the phone and sends them as daily summaries. Used while the
/// app is open and by the background check-in. Never sends anything finer than a daily total per app.
Future<UsageSyncResult> syncUsage({
  required PairedDevice session,
  required DeviceApi api,
  required UsageSource source,
  required KeyValueStore store,
}) async {
  if (!session.capabilities.contains(Capability.appUsage)) return const UsageSyncResult(UsageSyncOutcome.notAsked);
  try {
    if (!await source.hasAccess()) {
      await _reportAccess(session, api, store, granted: false);
      return const UsageSyncResult(UsageSyncOutcome.noAccess);
    }
    final now = clock.now();
    final today = DateTime(now.year, now.month, now.day);
    final yesterday = DateTime(now.year, now.month, now.day - 1);
    final tomorrow = DateTime(now.year, now.month, now.day + 1);
    final yesterdayApps = await source.usageBetween(yesterday, today);
    final todayApps = await source.usageBetween(today, tomorrow);
    await api.uploadUsage(
      session.deviceId,
      session.credential,
      timezone: await source.timeZone(),
      days: {yesterday: yesterdayApps, today: todayApps},
    );
    await store.write(usageAccessReportedKey, 'granted'); // the server records access with every upload
    return UsageSyncResult(UsageSyncOutcome.sent, today: todayApps);
  } on UsageAccessMissing {
    await _reportAccess(session, api, store, granted: false);
    return const UsageSyncResult(UsageSyncOutcome.noAccess);
  } on ApiException catch (e) {
    if (e.isUnauthorized) return const UsageSyncResult(UsageSyncOutcome.unlinked);
    if (e.statusCode == 409) return const UsageSyncResult(UsageSyncOutcome.paused);
    return const UsageSyncResult(UsageSyncOutcome.failed);
  } on Object {
    return const UsageSyncResult(UsageSyncOutcome.failed);
  }
}

Future<void> _reportAccess(PairedDevice session, DeviceApi api, KeyValueStore store, {required bool granted}) async {
  final value = granted ? 'granted' : 'missing';
  if (await store.read(usageAccessReportedKey) == value) return;
  try {
    await api.reportUsageAccess(session.deviceId, session.credential, granted: granted);
    await store.write(usageAccessReportedKey, value);
  } on ApiException {
    // Reported again on the next sync.
  }
}
