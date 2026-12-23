import 'package:flutter_local_notifications/flutter_local_notifications.dart';

/// The notification that stays on the phone while status is shared in the background. Background sharing is only
/// ever on while this can be shown: if the child (or Android) blocks notifications, background sharing stops.
abstract interface class StatusNotice {
  /// Whether notifications may be shown right now (no dialog).
  Future<bool> isAllowed();

  /// Shows Android's own permission dialog where needed (Android 13+). Never bypassed.
  Future<bool> requestPermission();

  /// [appUsage]: the check-in also sends daily app-usage totals, so the notice says so.
  Future<void> show({required String familyName, bool appUsage = false});

  Future<void> hide();
}

class LocalStatusNotice implements StatusNotice {
  LocalStatusNotice({FlutterLocalNotificationsPlugin? plugin}) : _plugin = plugin ?? FlutterLocalNotificationsPlugin();

  static const _id = 4101;
  static const _channel = AndroidNotificationDetails(
    'status_sharing',
    'Status sharing',
    channelDescription: 'Shown while this phone shares its battery and network status with your family.',
    importance: Importance.low,
    priority: Priority.low,
    ongoing: true,
    autoCancel: false,
    onlyAlertOnce: true,
    showWhen: false,
    icon: '@mipmap/ic_launcher',
  );

  final FlutterLocalNotificationsPlugin _plugin;
  bool _ready = false;

  Future<void> _init() async {
    if (_ready) return;
    await _plugin.initialize(
      settings: const InitializationSettings(android: AndroidInitializationSettings('@mipmap/ic_launcher')),
    );
    _ready = true;
  }

  AndroidFlutterLocalNotificationsPlugin? get _android =>
      _plugin.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();

  @override
  Future<bool> isAllowed() async {
    await _init();
    return await _android?.areNotificationsEnabled() ?? false;
  }

  @override
  Future<bool> requestPermission() async {
    await _init();
    if (await isAllowed()) return true;
    return await _android?.requestNotificationsPermission() ?? false;
  }

  @override
  Future<void> show({required String familyName, bool appUsage = false}) async {
    await _init();
    await _plugin.show(
      id: _id,
      title: 'Sharing device status with $familyName',
      body:
          '${appUsage ? 'Battery, network and daily app usage' : 'Battery and network'}, about every 15 minutes. '
          'Open Family Safety to turn this off.',
      notificationDetails: const NotificationDetails(android: _channel),
    );
  }

  @override
  Future<void> hide() async {
    await _init();
    await _plugin.cancel(id: _id);
  }
}
