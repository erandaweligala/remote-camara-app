import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:fs_core/fs_core.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

/// A connected socket. An interface so the client can be tested without a server.
abstract interface class LiveSocket {
  Stream<String> get messages;
  void send(String message);
  Future<void> close();

  /// Server close code after [messages] is done (4401 = token missing or expired).
  int? get closeCode;
}

typedef LiveSocketConnector = Future<LiveSocket> Function(Uri uri);

Future<LiveSocket> connectWebSocket(Uri uri) async {
  final channel = WebSocketChannel.connect(uri);
  await channel.ready;
  return _ChannelSocket(channel);
}

class _ChannelSocket implements LiveSocket {
  _ChannelSocket(this._channel);

  final WebSocketChannel _channel;

  @override
  Stream<String> get messages => _channel.stream.where((m) => m is String).cast<String>();

  @override
  void send(String message) => _channel.sink.add(message);

  @override
  Future<void> close() async => _channel.sink.close();

  @override
  int? get closeCode => _channel.closeCode;
}

enum LiveConnectionState { offline, connecting, live }

/// Follows one family's events over `/ws` (spec §8): authenticates with a short-lived access token as the first
/// message, re-subscribes after every reconnect, reconnects with exponential backoff and jitter, and emits
/// [resyncs] after each (re)connection so screens re-read state that may have changed while disconnected.
class LiveEventsClient {
  LiveEventsClient({
    required this.uri,
    required this.connector,
    required this.accessToken,
    this.pingInterval = const Duration(seconds: 30),
    this.maxBackoff = const Duration(seconds: 30),
    Random? random,
  }) : _random = random ?? Random();

  final Uri uri;
  final LiveSocketConnector connector;

  /// Returns a currently valid access token, or null when signed out.
  final Future<String?> Function() accessToken;
  final Duration pingInterval;
  final Duration maxBackoff;
  final Random _random;

  final _events = StreamController<FamilyLiveEvent>.broadcast();
  final _resyncs = StreamController<void>.broadcast();
  final _state = StreamController<LiveConnectionState>.broadcast();
  final _seen = <String>{};

  String? _familyId;
  LiveSocket? _socket;
  StreamSubscription<String>? _sub;
  Timer? _ping;
  Timer? _retry;
  int _failures = 0;
  bool _running = false;
  LiveConnectionState _current = LiveConnectionState.offline;

  Stream<FamilyLiveEvent> get events => _events.stream;
  Stream<void> get resyncs => _resyncs.stream;
  Stream<LiveConnectionState> get states => _state.stream;
  LiveConnectionState get state => _current;

  /// Starts following [familyId]; switching family reconnects.
  void follow(String familyId) {
    if (_running && _familyId == familyId) return;
    _familyId = familyId;
    _running = true;
    _reconnectNow();
  }

  Future<void> stop() async {
    _running = false;
    _retry?.cancel();
    _setState(LiveConnectionState.offline);
    await _teardown();
  }

  Future<void> dispose() async {
    await stop();
    await _events.close();
    await _resyncs.close();
    await _state.close();
  }

  void _reconnectNow() {
    _retry?.cancel();
    unawaited(_connect());
  }

  Future<void> _connect() async {
    await _teardown();
    if (!_running) return;
    _setState(LiveConnectionState.connecting);
    try {
      final token = await accessToken();
      if (token == null || !_running) {
        _scheduleRetry();
        return;
      }
      final socket = await connector(uri);
      if (!_running) {
        await socket.close();
        return;
      }
      _socket = socket;
      _sub = socket.messages.listen(_onMessage, onDone: _onClosed, onError: (_) => _onClosed());
      socket.send(jsonEncode({'type': 'AUTH', 'accessToken': token}));
    } catch (_) {
      _scheduleRetry();
    }
  }

  void _onMessage(String raw) {
    final Object? decoded;
    try {
      decoded = jsonDecode(raw);
    } on FormatException {
      return;
    }
    if (decoded is! Map<String, dynamic>) return;
    switch (decoded['type']) {
      case 'AUTH_OK':
        _socket?.send(jsonEncode({'type': 'SUBSCRIBE', 'familyId': _familyId}));
      case 'SUBSCRIBED':
        _failures = 0;
        _setState(LiveConnectionState.live);
        _ping?.cancel();
        _ping = Timer.periodic(pingInterval, (_) => _socket?.send(jsonEncode({'type': 'PING'})));
        _resyncs.add(null);
      case 'PONG':
        break;
      case 'ERROR':
        // e.g. not a guardian of this family any more: retrying would not help.
        unawaited(stop());
      default:
        final event = FamilyLiveEvent.tryParse(decoded);
        if (event == null || event.familyId != _familyId) return;
        if (!_seen.add(event.eventId)) return; // duplicate delivery
        if (_seen.length > 500) _seen.remove(_seen.first);
        _events.add(event);
    }
  }

  void _onClosed() {
    final code = _socket?.closeCode;
    unawaited(_teardown());
    if (!_running) return;
    // An expired token closes with 4401: reconnect at once with a fresh one, but back off if it keeps failing.
    if (code == 4401 && _failures == 0) {
      _failures++;
      _reconnectNow();
    } else {
      _scheduleRetry();
    }
  }

  void _scheduleRetry() {
    if (!_running) return;
    _setState(LiveConnectionState.offline);
    final exp = min(_failures, 5);
    _failures++;
    final base = Duration(seconds: 1 << exp);
    final capped = base > maxBackoff ? maxBackoff : base;
    final jitter = Duration(milliseconds: _random.nextInt(capped.inMilliseconds ~/ 2 + 1));
    _retry?.cancel();
    _retry = Timer(capped + jitter, _reconnectNow);
  }

  Future<void> _teardown() async {
    _ping?.cancel();
    _ping = null;
    final sub = _sub;
    final socket = _socket;
    _sub = null;
    _socket = null;
    await sub?.cancel();
    await socket?.close();
  }

  void _setState(LiveConnectionState s) {
    if (_current == s || _state.isClosed) return;
    _current = s;
    _state.add(s);
  }
}
