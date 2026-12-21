import 'package:fs_core/fs_core.dart';

/// The child's own choice, kept on the phone so the background job can see it without the server.
class BackgroundFlag {
  const BackgroundFlag(this._store);

  static const key = 'child.backgroundReporting';
  final KeyValueStore _store;

  Future<bool> isOn() async => await _store.read(key) == 'on';

  Future<void> set({required bool on}) => on ? _store.write(key, 'on') : _store.delete(key);
}
