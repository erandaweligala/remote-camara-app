import 'dart:convert';

import 'package:fs_core/fs_core.dart';
import 'package:workmanager/workmanager.dart' as wm;

import '../child_session.dart';
import '../device_api.dart';
import '../status_signals.dart';
import '../usage/usage_source.dart';
import '../usage/usage_sync.dart';
import 'background_flag.dart';
import 'background_scheduler.dart';
import 'status_notice.dart';

enum CheckInOutcome { sent, stopped, failed }

/// One background check-in. Stops itself (cancels the schedule, removes the notice, clears the flag) whenever it
/// no longer may run: phone unlinked, the child turned it off or paused sharing, or notifications are blocked so
/// the phone could not show that it is sharing.
Future<CheckInOutcome> runStatusCheckIn({
  required KeyValueStore store,
  required DeviceApi api,
  required StatusSignals signals,
  required StatusNotice notice,
  required BackgroundScheduler scheduler,
  UsageSource? usage,
}) async {
  final flag = BackgroundFlag(store);
  Future<CheckInOutcome> stop({bool tellServer = false, PairedDevice? session}) async {
    await scheduler.cancel();
    await notice.hide();
    await flag.set(on: false);
    if (tellServer && session != null) {
      try {
        await api.setBackgroundReporting(session.deviceId, session.credential, enabled: false);
      } on Object {
        // The app reconciles with the server the next time it is opened.
      }
    }
    return CheckInOutcome.stopped;
  }

  final raw = await store.read(ChildSession.storageKey);
  if (raw == null || !await flag.isOn()) return stop();
  final session = PairedDevice.fromJson(jsonDecode(raw) as Map<String, dynamic>);

  if (!await notice.isAllowed()) return stop(tellServer: true, session: session);
  final sharesUsage = usage != null && session.capabilities.contains(Capability.appUsage);
  // Re-shown each run in case it was swiped away.
  await notice.show(familyName: session.familyName, appUsage: sharesUsage);

  try {
    await api.sendStatus(session.deviceId, session.credential, await signals.read());
    if (sharesUsage) {
      // Independent of status: a pause or missing Usage Access only skips usage.
      await syncUsage(session: session, api: api, source: usage, store: store);
    }
    return CheckInOutcome.sent;
  } on ApiException catch (e) {
    if (e.isUnauthorized || e.statusCode == 409 || e.statusCode == 404) return stop();
    return CheckInOutcome.failed;
  } on Object {
    return CheckInOutcome.failed;
  }
}

/// Entry point WorkManager calls in a background isolate.
@pragma('vm:entry-point')
void backgroundDispatcher() {
  wm.Workmanager().executeTask((task, _) async {
    if (task != statusCheckInTask) return true;
    await runStatusCheckIn(
      store: SecureKeyValueStore(),
      api: HttpDeviceApi(createDio(ApiConfig.fromEnvironment())),
      signals: PlatformStatusSignals(),
      notice: LocalStatusNotice(),
      scheduler: WorkmanagerScheduler(),
      usage: const PlatformUsageSource(),
    );
    return true; // the periodic schedule is the retry; avoid extra back-to-back attempts
  });
}
