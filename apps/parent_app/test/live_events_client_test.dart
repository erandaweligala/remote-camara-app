import 'dart:math';

import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fs_core/fs_core.dart';
import 'package:parent_app/core/live_events.dart';

import 'fakes.dart';

void main() {
  LiveEventsClient client(FakeLiveServer server, {List<String?>? tokens}) {
    final queue = tokens ?? <String?>[];
    return LiveEventsClient(
      uri: Uri.parse('ws://test/ws'),
      connector: server.connect,
      accessToken: () async => queue.isEmpty ? 'token' : queue.removeAt(0),
      random: Random(1),
    );
  }

  Map<String, dynamic> event(String id, {String family = 'f1'}) => {
    'eventId': id,
    'type': 'DEVICE_ONLINE',
    'occurredAt': '2026-12-21T12:00:00Z',
    'familyId': family,
    'deviceId': 'd1',
    'payload': <String, dynamic>{},
  };

  test('authenticates first, subscribes, and delivers each event once, for its family only', () {
    fakeAsync((async) {
      final server = FakeLiveServer();
      final c = client(server);
      final got = <FamilyLiveEvent>[];
      var resyncs = 0;
      c.events.listen(got.add);
      c.resyncs.listen((_) => resyncs++);

      c.follow('f1');
      async.flushMicrotasks();
      expect(server.received.map((m) => m['type']).toList(), ['AUTH', 'SUBSCRIBE']);
      expect(server.received.first['accessToken'], 'token');
      expect(c.state, LiveConnectionState.live);
      expect(resyncs, 1);

      server.push(event('e1'));
      server.push(event('e1')); // duplicate delivery
      server.push(event('e2', family: 'someone-else'));
      server.push({'type': 'NOT_AN_EVENT'});
      async.flushMicrotasks();
      expect(got.map((e) => e.eventId), ['e1']);
      c.dispose();
      async.flushMicrotasks();
    });
  });

  test('reconnects with backoff after a drop and resyncs', () {
    fakeAsync((async) {
      final server = FakeLiveServer();
      final c = client(server);
      var resyncs = 0;
      c.resyncs.listen((_) => resyncs++);
      c.follow('f1');
      async.flushMicrotasks();

      server.reachable = false;
      server.dropAll();
      async.flushMicrotasks();
      expect(c.state, LiveConnectionState.offline);

      async.elapse(const Duration(seconds: 10)); // several failed attempts
      expect(server.sockets, hasLength(1));
      server.reachable = true;
      async.elapse(const Duration(seconds: 40)); // at most the 30 s cap plus jitter
      expect(c.state, LiveConnectionState.live);
      expect(server.sockets, hasLength(2));
      expect(resyncs, 2);
      c.dispose();
      async.flushMicrotasks();
    });
  });

  test('an expired token (4401) reconnects at once with a fresh one', () {
    fakeAsync((async) {
      final server = FakeLiveServer();
      final c = client(server, tokens: ['old', 'fresh']);
      c.follow('f1');
      async.flushMicrotasks();
      server.dropAll(code: 4401);
      async.flushMicrotasks();
      expect(server.received.where((m) => m['type'] == 'AUTH').map((m) => m['accessToken']), ['old', 'fresh']);
      expect(c.state, LiveConnectionState.live);
      c.dispose();
      async.flushMicrotasks();
    });
  });

  test('a refused subscription stops retrying', () {
    fakeAsync((async) {
      final server = FakeLiveServer();
      final c = client(server);
      c.follow('f1');
      async.flushMicrotasks();
      server.push({'type': 'ERROR', 'code': 'NOT_FOUND'});
      async.flushMicrotasks();
      async.elapse(const Duration(minutes: 2));
      expect(c.state, LiveConnectionState.offline);
      expect(server.sockets, hasLength(1));
      c.dispose();
      async.flushMicrotasks();
    });
  });

  test('signed out: no socket is opened', () {
    fakeAsync((async) {
      final server = FakeLiveServer();
      final c = client(server, tokens: [null]);
      c.follow('f1');
      async.flushMicrotasks();
      expect(server.sockets, isEmpty);
      c.dispose();
      async.flushMicrotasks();
    });
  });
}
