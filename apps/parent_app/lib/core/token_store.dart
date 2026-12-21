import 'package:fs_core/fs_core.dart';

/// Parent session tokens, persisted in secure storage and cached in memory.
class TokenStore {
  TokenStore(this._store);

  static const _accessKey = 'parent.accessToken';
  static const _refreshKey = 'parent.refreshToken';

  final KeyValueStore _store;
  String? _access;
  String? _refresh;
  bool _loaded = false;

  Future<void> _load() async {
    if (_loaded) return;
    _access = await _store.read(_accessKey);
    _refresh = await _store.read(_refreshKey);
    _loaded = true;
  }

  Future<String?> accessToken() async {
    await _load();
    return _access;
  }

  Future<String?> refreshToken() async {
    await _load();
    return _refresh;
  }

  Future<bool> hasSession() async => (await refreshToken()) != null;

  Future<void> save(TokenPair tokens) async {
    _access = tokens.accessToken;
    _refresh = tokens.refreshToken;
    _loaded = true;
    await _store.write(_accessKey, tokens.accessToken);
    await _store.write(_refreshKey, tokens.refreshToken);
  }

  /// Replaces only the access token (after step-up); the refresh token is unchanged.
  Future<void> saveAccessToken(String token) async {
    await _load();
    _access = token;
    await _store.write(_accessKey, token);
  }

  Future<void> clear() async {
    _access = null;
    _refresh = null;
    _loaded = true;
    await _store.delete(_accessKey);
    await _store.delete(_refreshKey);
  }
}
