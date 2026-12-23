import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:fs_core/fs_core.dart';

import '../child_session.dart';
import '../providers.dart';
import 'background_flag.dart';

enum EnableResult { enabled, permissionDenied }

final backgroundReportingProvider = AsyncNotifierProvider<BackgroundReporting, bool>(BackgroundReporting.new);

/// The child's "also share when the app is closed" choice. On only with the child's action, only while the
/// phone can show the status notification, and always switchable off from the phone.
class BackgroundReporting extends AsyncNotifier<bool> {
  BackgroundFlag get _flag => BackgroundFlag(ref.read(keyValueStoreProvider));

  @override
  Future<bool> build() => _flag.isOn();

  Future<EnableResult> enable() async {
    final session = ref.read(childSessionProvider).value;
    if (session == null) return EnableResult.permissionDenied;
    final notice = ref.read(statusNoticeProvider);
    if (!await notice.requestPermission()) return EnableResult.permissionDenied;
    final status = await ref
        .read(deviceApiProvider)
        .setBackgroundReporting(session.deviceId, session.credential, enabled: true);
    await _flag.set(on: true);
    await ref.read(backgroundSchedulerProvider).schedule(status.backgroundInterval);
    await notice.show(familyName: session.familyName, appUsage: session.capabilities.contains(Capability.appUsage));
    state = const AsyncData(true);
    ref.invalidate(selfDeviceProvider);
    return EnableResult.enabled;
  }

  /// Stops on the phone first, so it is off even without a connection; the server is told afterwards.
  Future<void> disable() async {
    await stopLocally();
    final session = ref.read(childSessionProvider).value;
    if (session == null) return;
    await ref.read(deviceApiProvider).setBackgroundReporting(session.deviceId, session.credential, enabled: false);
    ref.invalidate(selfDeviceProvider);
  }

  Future<void> stopLocally() async {
    await ref.read(backgroundSchedulerProvider).cancel();
    await ref.read(statusNoticeProvider).hide();
    await _flag.set(on: false);
    state = const AsyncData(false);
  }

  /// Brings phone and server in line when the app shows the device: a pause, a block on notifications or a
  /// change made elsewhere turns background sharing off; a stale "on" on the server is corrected.
  Future<void> reconcile(Device device) async {
    final session = ref.read(childSessionProvider).value;
    if (session == null) return;
    final api = ref.read(deviceApiProvider);
    final localOn = await _flag.isOn();
    final statusState = device.stateOf(Capability.deviceStatus);
    final sharing =
        device.status == DeviceStatus.active && statusState != null && statusState != CapabilityState.pausedByChild;
    try {
      if (localOn) {
        final allowed = await ref.read(statusNoticeProvider).isAllowed();
        if (!sharing || !device.backgroundReporting || !allowed) {
          await stopLocally();
          if (device.backgroundReporting) {
            await api.setBackgroundReporting(session.deviceId, session.credential, enabled: false);
            ref.invalidate(selfDeviceProvider);
          }
        } else {
          await ref
              .read(statusNoticeProvider)
              .show(familyName: session.familyName, appUsage: session.capabilities.contains(Capability.appUsage));
        }
      } else if (device.backgroundReporting) {
        await api.setBackgroundReporting(session.deviceId, session.credential, enabled: false);
        ref.invalidate(selfDeviceProvider);
      }
    } on ApiException {
      // Tried again the next time the app opens.
    }
  }
}
