import 'package:workmanager/workmanager.dart' as wm;

/// Runs the status check-in periodically while the app is closed (Android WorkManager: 15 minutes at best,
/// later under Doze or battery saver; the parent app shows that as "checking in", never as live).
abstract interface class BackgroundScheduler {
  Future<void> schedule(Duration every);

  Future<void> cancel();
}

const statusCheckInTask = 'family_safety.status_check_in';

class WorkmanagerScheduler implements BackgroundScheduler {
  @override
  Future<void> schedule(Duration every) => wm.Workmanager().registerPeriodicTask(
    statusCheckInTask,
    statusCheckInTask,
    frequency: every < const Duration(minutes: 15) ? const Duration(minutes: 15) : every,
    constraints: wm.Constraints(networkType: wm.NetworkType.connected),
    existingWorkPolicy: wm.ExistingPeriodicWorkPolicy.update,
  );

  @override
  Future<void> cancel() => wm.Workmanager().cancelByUniqueName(statusCheckInTask);
}
