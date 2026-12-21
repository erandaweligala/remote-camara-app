import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:fs_core/fs_core.dart';

import '../features/auth/auth_controller.dart';
import 'auth_interceptor.dart';
import 'parent_api.dart';
import 'token_store.dart';

final apiConfigProvider = Provider<ApiConfig>((ref) => ApiConfig.fromEnvironment());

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
