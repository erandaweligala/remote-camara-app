import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fs_usage_stats/fs_usage_stats.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('fs_usage_stats');
  final calls = <MethodCall>[];
  Object? Function(MethodCall) handler = (_) => null;

  setUp(() {
    calls.clear();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      return handler(call);
    });
  });

  test('parses per-app totals and passes the period in millis', () async {
    handler = (_) => [
      {'packageName': 'com.example.video', 'label': 'Video', 'foregroundSeconds': 3600},
    ];
    final start = DateTime.utc(2026, 12, 20);
    final rows = await const FsUsageStats().usageBetween(start, start.add(const Duration(days: 1)));
    expect(rows.single.label, 'Video');
    expect(rows.single.foregroundSeconds, 3600);
    expect(calls.single.arguments, {
      'startMillis': start.millisecondsSinceEpoch,
      'endMillis': start.add(const Duration(days: 1)).millisecondsSinceEpoch,
    });
  });

  test('missing Usage Access becomes UsageAccessMissing', () async {
    handler = (_) => throw PlatformException(code: 'NO_ACCESS');
    expect(
      () => const FsUsageStats().usageBetween(DateTime.utc(2026), DateTime.utc(2026, 1, 2)),
      throwsA(isA<UsageAccessMissing>()),
    );
  });

  test('access check is false when the platform has no plugin', () async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(channel, null);
    expect(await const FsUsageStats().hasAccess(), isFalse);
  });
}
