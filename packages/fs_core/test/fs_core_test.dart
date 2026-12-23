import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fs_core/fs_core.dart';

void main() {
  group('pairingCodeFromScan', () {
    test('extracts the code from our QR payload', () {
      expect(pairingCodeFromScan('familysafety://pair?code=AB12-CD34-EF56'), 'AB12-CD34-EF56');
    });
    test('rejects unrelated QR codes', () {
      expect(pairingCodeFromScan('https://example.com/?code=AB12'), isNull);
      expect(pairingCodeFromScan('familysafety://pair'), isNull);
      expect(pairingCodeFromScan('hello'), isNull);
    });
  });

  group('Capability', () {
    test('parses known values and skips unknown ones', () {
      expect(Capability.listFromJson(['LOCATION', 'FUTURE_THING', 'DEVICE_STATUS']), [
        Capability.location,
        Capability.deviceStatus,
      ]);
    });
  });

  group('time helpers', () {
    final now = DateTime.utc(2026, 1, 1, 12);
    test('timeAgo', () {
      expect(timeAgo(now.subtract(const Duration(seconds: 10)), now: now), 'just now');
      expect(timeAgo(now.subtract(const Duration(minutes: 5)), now: now), '5 min ago');
      expect(timeAgo(now.subtract(const Duration(hours: 3)), now: now), '3 h ago');
      expect(timeAgo(now.subtract(const Duration(days: 1)), now: now), '1 day ago');
    });
    test('isStale treats missing timestamps as stale', () {
      expect(isStale(null, now: now), isTrue);
      expect(isStale(now.subtract(const Duration(minutes: 1)), now: now), isFalse);
      expect(isStale(now.subtract(const Duration(minutes: 10)), now: now), isTrue);
    });
    test('countdown clamps at zero', () {
      expect(countdown(const Duration(minutes: 4, seconds: 7)), '04:07');
      expect(countdown(const Duration(seconds: -3)), '00:00');
    });
  });

  group('ApiException.fromDio', () {
    RequestOptions opts() => RequestOptions(path: '/x');

    test('maps problem details including field errors', () {
      final e = ApiException.fromDio(
        DioException(
          requestOptions: opts(),
          response: Response(
            requestOptions: opts(),
            statusCode: 400,
            data: {
              'code': 'VALIDATION_FAILED',
              'detail': 'Request validation failed',
              'fields': {'email': 'must be a well-formed email address'},
            },
          ),
        ),
      );
      expect(e.code, 'VALIDATION_FAILED');
      expect(e.fieldErrors['email'], contains('email'));
    });

    test('maps connection failures to a network error', () {
      final e = ApiException.fromDio(DioException(requestOptions: opts(), type: DioExceptionType.connectionError));
      expect(e.isNetworkError, isTrue);
    });
  });

  test('Device parses backend JSON', () {
    final d = Device.fromJson({
      'id': 'd1',
      'familyId': 'f1',
      'childProfileId': 'c1',
      'platform': 'ANDROID',
      'deviceName': 'Phone',
      'status': 'PENDING_CONFIRMATION',
      'lastSeenAt': '2026-12-21T10:00:00Z',
    });
    expect(d.status, DeviceStatus.pendingConfirmation);
    expect(d.lastSeenAt, DateTime.utc(2026, 12, 21, 10));
  });

  group('LoginResult', () {
    test('parses an authenticated login', () {
      final r = LoginResult.fromJson({
        'status': 'AUTHENTICATED',
        'accessToken': 'a',
        'accessTokenExpiresAt': '2030-01-01T00:00:00Z',
        'refreshToken': 'r',
        'refreshTokenExpiresAt': '2030-01-01T00:00:00Z',
      });
      expect(r, isA<LoginAuthenticated>());
      expect((r as LoginAuthenticated).tokens.refreshToken, 'r');
    });
    test('parses an MFA challenge', () {
      final r = LoginResult.fromJson({
        'status': 'MFA_REQUIRED',
        'mfaChallengeToken': 'fsm_x',
        'mfaChallengeExpiresAt': '2030-01-01T00:00:00Z',
      });
      expect((r as LoginMfaRequired).challengeToken, 'fsm_x');
    });
  });

  test('TotpSetup groups the secret for manual entry', () {
    expect(const TotpSetup(secret: 'ABCDEFGHIJ', otpauthUri: 'x').groupedSecret, 'ABCD EFGH IJ');
  });

  group('device status', () {
    final now = DateTime.utc(2026, 12, 21, 12);
    Map<String, dynamic> deviceJson({bool online = true, DateTime? lastSeen}) => {
      'id': 'd1',
      'familyId': 'f1',
      'childProfileId': 'c1',
      'platform': 'ANDROID',
      'deviceName': 'Phone',
      'status': 'ACTIVE',
      'lastSeenAt': (lastSeen ?? now).toIso8601String(),
      'online': online,
      'live': online,
      'battery': {'percent': 81, 'charging': true, 'recordedAt': now.toIso8601String()},
      'network': {'type': 'WIFI', 'recordedAt': now.toIso8601String()},
      'capabilities': [
        {'capability': 'DEVICE_STATUS', 'state': 'AVAILABLE'},
        {'capability': 'LOCATION', 'state': 'SOMETHING_NEW'},
        {'capability': 'TELEPORT', 'state': 'AVAILABLE'},
      ],
    };

    test('parses battery, network and capability states; unknown values are never shown as working', () {
      final d = Device.fromJson(deviceJson());
      expect(d.battery!.percent, 81);
      expect(d.battery!.charging, isTrue);
      expect(d.network!.type, NetworkType.wifi);
      expect(d.stateOf(Capability.deviceStatus), CapabilityState.available);
      expect(d.stateOf(Capability.location), CapabilityState.unsupported);
      expect(d.capabilities, hasLength(2));
    });

    test('isLive needs the server flag and a recent last contact', () {
      expect(isLive(Device.fromJson(deviceJson()), now: now.add(const Duration(minutes: 1))), isTrue);
      expect(isLive(Device.fromJson(deviceJson()), now: now.add(const Duration(minutes: 4))), isFalse);
      expect(isLive(Device.fromJson(deviceJson(online: false)), now: now), isFalse);
    });

    test('a background-reporting device between check-ins is "checking in", never online', () {
      final json = deviceJson(lastSeen: now)
        ..['live'] = false
        ..['backgroundReporting'] = true;
      final d = Device.fromJson(json);
      expect(presenceOf(d, now: now.add(const Duration(minutes: 20))), Presence.checkingIn);
      expect(presenceOf(d, now: now.add(const Duration(minutes: 50))), Presence.offline);
      expect(isLive(d, now: now), isFalse);
    });

    test('live status and live events parse', () {
      final s = DeviceLiveStatus.fromJson({
        'deviceId': 'd1',
        'online': false,
        'capabilities': [
          {'capability': 'DEVICE_STATUS', 'state': 'PAUSED_BY_CHILD'},
        ],
        'heartbeatIntervalSeconds': 30,
        'offlineAfterSeconds': 90,
      });
      expect(s.stateOf(Capability.deviceStatus), CapabilityState.pausedByChild);
      expect(s.heartbeatInterval, const Duration(seconds: 30));
      expect(s.battery, isNull);

      final e = FamilyLiveEvent.tryParse({
        'eventId': 'e1',
        'type': 'DEVICE_ONLINE',
        'occurredAt': now.toIso8601String(),
        'familyId': 'f1',
        'deviceId': 'd1',
        'payload': <String, dynamic>{},
      });
      expect(e!.type, 'DEVICE_ONLINE');
      expect(FamilyLiveEvent.tryParse({'type': 'AUTH_OK'}), isNull);
    });

    test('websocket url follows the API scheme', () {
      expect(const ApiConfig(baseUrl: 'https://api.example.com').liveEventsUri.toString(), 'wss://api.example.com/ws');
      expect(const ApiConfig(baseUrl: 'http://10.0.2.2:8080').liveEventsUri.toString(), 'ws://10.0.2.2:8080/ws');
    });
  });

  group('usage', () {
    test('duration text', () {
      expect(durationText(30), 'under 1 min');
      expect(durationText(45 * 60), '45 min');
      expect(durationText(3600), '1 h');
      expect(durationText(3600 + 5 * 60), '1 h 5 min');
    });

    test('dates are local calendar days', () {
      expect(isoDate(DateTime(2026, 3, 7, 23, 59)), '2026-03-07');
      expect(parseIsoDate('2026-03-07'), DateTime(2026, 3, 7));
    });

    test('summary parses days and lists every date in range', () {
      final s = UsageSummary.fromJson({
        'deviceId': 'd-1',
        'state': 'AVAILABLE',
        'timezone': 'Asia/Colombo',
        'from': '2026-12-17',
        'to': '2026-12-23',
        'lastUploadedAt': '2026-12-23T10:00:00Z',
        'days': [
          {
            'date': '2026-12-23',
            'totalSeconds': 600,
            'apps': [
              {'packageName': 'c', 'label': 'Chat', 'foregroundSeconds': 600},
            ],
          },
        ],
      });
      expect(s.state, CapabilityState.available);
      expect(s.dates, hasLength(7));
      expect(s.dayOf(DateTime(2026, 12, 23))!.apps.single.label, 'Chat');
      expect(s.dayOf(DateTime(2026, 12, 22)), isNull, reason: 'missing days are unknown, not zero');
    });
  });

  group('rules', () {
    // 2026-12-21 is a Monday.
    const overnight = DowntimeWindow(dayOfWeek: 1, start: 21 * 60, end: 7 * 60);
    const evening = DowntimeWindow(dayOfWeek: 3, start: 20 * 60, end: 21 * 60);

    test('windows contain local times, including past midnight', () {
      expect(overnight.contains(DateTime(2026, 12, 21, 20, 59)), isFalse);
      expect(overnight.contains(DateTime(2026, 12, 21, 21, 0)), isTrue);
      expect(overnight.contains(DateTime(2026, 12, 22, 6, 59)), isTrue, reason: 'Tuesday morning');
      expect(overnight.contains(DateTime(2026, 12, 22, 7, 0)), isFalse);
      expect(overnight.contains(DateTime(2026, 12, 21, 6, 0)), isFalse, reason: "Monday morning is Sunday's night");
      expect(evening.contains(DateTime(2026, 12, 23, 20, 30)), isTrue);
      expect(evening.contains(DateTime(2026, 12, 23, 21, 0)), isFalse);
      const sunday = DowntimeWindow(dayOfWeek: 7, start: 22 * 60, end: 6 * 60);
      expect(sunday.contains(DateTime(2026, 12, 21, 5, 0)), isTrue, reason: 'wraps to Monday');
    });

    test('end of the current window', () {
      expect(overnight.endAfter(DateTime(2026, 12, 21, 22, 0)), DateTime(2026, 12, 22, 7, 0));
      expect(overnight.endAfter(DateTime(2026, 12, 22, 1, 0)), DateTime(2026, 12, 22, 7, 0));
      expect(evening.endAfter(DateTime(2026, 12, 23, 20, 10)), DateTime(2026, 12, 23, 21, 0));
    });

    test('parse and round-trip', () {
      final r = DeviceRules.fromJson({
        'deviceId': 'd-1',
        'timezone': 'Asia/Colombo',
        'screenTime': {'enabled': true, 'dailyLimitMinutes': 90},
        'downtime': {
          'enabled': true,
          'windows': [
            {'dayOfWeek': 1, 'start': '21:00:00', 'end': '07:00:00'},
          ],
        },
        'version': '1-2',
      });
      expect(r.activeLimitMinutes, 90);
      expect(r.windows.single, overnight);
      expect(r.windows.single.label, 'Mon 21:00 – 07:00 (next day)');
      expect(r.downtimeAt(DateTime(2026, 12, 21, 23)), overnight);
      expect(DeviceRules.fromJson(r.toJson()).windows.single, overnight);
      final none = DeviceRules.fromJson({
        'deviceId': 'd-1',
        'downtime': {'enabled': false, 'windows': []},
      });
      expect(none.hasAnyRule, isFalse);
      expect(none.downtimeAt(DateTime(2026, 12, 21, 23)), isNull);
    });
  });
}
