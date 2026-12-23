import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:fs_core/fs_core.dart';

import 'child_session.dart';
import 'device_api.dart';
import 'device_info.dart';
import 'background/background_scheduler.dart';
import 'background/status_notice.dart';
import 'status_signals.dart';
import 'usage/usage_source.dart';

final apiConfigProvider = Provider<ApiConfig>((ref) => ApiConfig.fromEnvironment());

final keyValueStoreProvider = Provider<KeyValueStore>((ref) => SecureKeyValueStore());

final deviceApiProvider = Provider<DeviceApi>((ref) => HttpDeviceApi(createDio(ref.watch(apiConfigProvider))));

final deviceInfoProvider = Provider<DeviceInfoSource>((ref) => PlatformDeviceInfoSource());

final statusSignalsProvider = Provider<StatusSignals>((ref) => PlatformStatusSignals());

final statusNoticeProvider = Provider<StatusNotice>((ref) => LocalStatusNotice());

final usageSourceProvider = Provider<UsageSource>((ref) => const PlatformUsageSource());

final backgroundSchedulerProvider = Provider<BackgroundScheduler>((ref) => WorkmanagerScheduler());

/// This device's server-side record. A 401 means a parent unlinked it.
final selfDeviceProvider = FutureProvider<Device?>((ref) async {
  final session = await ref.watch(childSessionProvider.future);
  if (session == null) return null;
  try {
    return await ref.read(deviceApiProvider).getSelf(session.deviceId, session.credential);
  } on ApiException catch (e) {
    if (e.isUnauthorized) {
      await ref.read(childSessionProvider.notifier).unlinkedRemotely();
      return null;
    }
    rethrow;
  }
});
