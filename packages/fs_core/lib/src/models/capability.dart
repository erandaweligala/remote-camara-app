/// Features a parent can request at pairing. Mirrors the backend `Capability` enum.
///
/// Requesting a capability grants nothing by itself: each one still needs the child's
/// consent and its own Android permission on the device.
enum Capability {
  deviceStatus('DEVICE_STATUS', 'Device status', 'Battery level, network type and when the device was last online.'),
  appUsage('APP_USAGE', 'App usage', 'Daily time spent in each app. Requires Usage Access in Android settings.'),
  screenTimeRules('SCREEN_TIME_RULES', 'Screen-time rules', 'Daily limits and downtime schedules set by your parent.'),
  location('LOCATION', 'Location', 'Your shared location. Requires location permission, and you can turn it off.'),
  screenSharingOnRequest(
    'SCREEN_SHARING_ON_REQUEST',
    'Screen sharing on request',
    'Your parent can ask to see your screen. You must approve every session, '
        'and a visible indicator is shown while it is active.',
  );

  const Capability(this.wireName, this.label, this.description);

  final String wireName;
  final String label;
  final String description;

  static Capability? fromWire(String value) {
    for (final c in values) {
      if (c.wireName == value) return c;
    }
    return null;
  }

  /// Parses a JSON list, skipping values this app version does not know.
  static List<Capability> listFromJson(Object? json) =>
      (json as List? ?? const []).map((e) => fromWire('$e')).whereType<Capability>().toList();
}

/// How a capability is currently available on a device (spec §9.4).
enum CapabilityState {
  available('Available'),
  permissionRequired('Permission required'),
  unsupported('Not available yet'),
  offline('Offline');

  const CapabilityState(this.label);
  final String label;
}
