/// Backend location. Override at build time:
/// `flutter run --dart-define=API_BASE_URL=https://api.example.com`.
///
/// The default targets a backend on the developer machine as seen from the Android emulator.
class ApiConfig {
  const ApiConfig({required this.baseUrl});

  factory ApiConfig.fromEnvironment() =>
      const ApiConfig(baseUrl: String.fromEnvironment('API_BASE_URL', defaultValue: 'http://10.0.2.2:8080'));

  final String baseUrl;

  String get apiRoot => '$baseUrl/api/v1';

  /// Live-updates socket: http → ws, https → wss.
  Uri get liveEventsUri => Uri.parse('${baseUrl.replaceFirst(RegExp('^http'), 'ws')}/ws');
}
