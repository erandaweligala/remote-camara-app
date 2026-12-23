import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:fs_core/fs_core.dart';

import '../features/auth/auth_controller.dart';
import 'auth_interceptor.dart';
import 'live_events.dart';
import 'parent_api.dart';
import 'push/push_messaging.dart';
import 'token_store.dart';

final apiConfigProvider = Provider<ApiConfig>((ref) => ApiConfig.fromEnvironment());

/// Replaced in main() with the Firebase channel when the build is configured for alerts.
final pushMessagingProvider = Provider<PushMessaging>((ref) => const DisabledPushMessaging());

final keyValueStoreProvider = Provider<KeyValueStore>((ref) => SecureKeyValueStore());

final tokenStoreProvider = Provider<TokenStore>((ref) => TokenStore(ref.watch(keyValueStoreProvider)));

final parentApiProvider = Provider<ParentApi>((ref) {
  final config = ref.watch(apiConfigProvider);
  final dio = createDio(config);
  dio.interceptors.add(
    AuthInterceptor(
      tokens: ref.watch(tokenStoreProvider),
      dio: dio,
      refreshDio: createDio(config),
      onSessionExpired: () => ref.read(authControllerProvider.notifier).sessionExpired(),
    ),
  );
  return HttpParentApi(dio);
});

/// The family the parent is managing. The MVP uses the parent's first family; null means none yet.
final currentFamilyProvider = FutureProvider<Family?>((ref) async {
  final me = await ref.watch(authControllerProvider.future);
  if (me == null) return null;
  final api = ref.watch(parentApiProvider);
  final families = await api.listFamilies();
  if (families.isEmpty) return null;
  return api.getFamily(families.first.id);
});

final familyDevicesProvider = FutureProvider.family<List<Device>, String>(
  (ref, familyId) => ref.watch(parentApiProvider).listDevices(familyId),
);

final deviceProvider = FutureProvider.family<Device, String>(
  (ref, deviceId) => ref.watch(parentApiProvider).getDevice(deviceId),
);

final usageProvider = FutureProvider.family<UsageSummary, String>(
  (ref, deviceId) => ref.watch(parentApiProvider).getUsage(deviceId),
);

final rulesProvider = FutureProvider.family<DeviceRules, String>(
  (ref, deviceId) => ref.watch(parentApiProvider).getRules(deviceId),
);

final liveSocketConnectorProvider = Provider<LiveSocketConnector>((ref) => connectWebSocket);

/// Live updates for the current family. Before each connection it makes one authenticated call, which refreshes
/// the access token if needed, so the socket always starts with a valid short-lived token.
final liveEventsProvider = Provider<LiveEventsClient>((ref) {
  final client = LiveEventsClient(
    uri: ref.watch(apiConfigProvider).liveEventsUri,
    connector: ref.watch(liveSocketConnectorProvider),
    accessToken: () async {
      try {
        await ref.read(parentApiProvider).me();
      } on ApiException {
        return null;
      }
      return ref.read(tokenStoreProvider).accessToken();
    },
  );
  ref.onDispose(client.dispose);
  return client;
});

final liveConnectionStateProvider = StreamProvider<LiveConnectionState>((ref) {
  final client = ref.watch(liveEventsProvider);
  return client.states;
});

/// Ticks so "x min ago" and the online/offline badge stay honest without new data.
final clockTickProvider = StreamProvider<DateTime>(
  (ref) => Stream.periodic(const Duration(seconds: 20), (_) => DateTime.now()),
);
