import 'dart:async';

import 'package:clock/clock.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:fs_core/fs_core.dart';

import '../child_session.dart';
import '../providers.dart';
import 'usage_sync.dart';

class UsageState {
  const UsageState({this.access, this.today = const [], this.lastSentAt, this.failed = false, this.busy = false});

  /// Null until checked.
  final bool? access;
  final List<AppUsage> today;
  final DateTime? lastSentAt;
  final bool failed;
  final bool busy;

  int get todaySeconds => today.fold(0, (sum, a) => sum + a.foregroundSeconds);

  UsageState copyWith({bool? access, List<AppUsage>? today, DateTime? lastSentAt, bool? failed, bool? busy}) =>
      UsageState(
        access: access ?? this.access,
        today: today ?? this.today,
        lastSentAt: lastSentAt ?? this.lastSentAt,
        failed: failed ?? this.failed,
        busy: busy ?? this.busy,
      );
}

final usageReporterProvider = NotifierProvider<UsageReporter, UsageState>(UsageReporter.new);

/// Sends daily app-usage totals while the app is open (at once, then every 15 minutes) and shows the child
/// exactly what was sent.
class UsageReporter extends Notifier<UsageState> {
  static const interval = Duration(minutes: 15);
  Timer? _timer;

  @override
  UsageState build() {
    ref.onDispose(() => _timer?.cancel());
    return const UsageState();
  }

  void start() {
    if (_timer != null) return;
    _timer = Timer.periodic(interval, (_) => unawaited(syncNow()));
    unawaited(syncNow());
  }

  void stop() {
    _timer?.cancel();
    _timer = null;
  }

  Future<void> syncNow() async {
    final session = ref.read(childSessionProvider).value;
    if (session == null) return stop();
    final result = await syncUsage(
      session: session,
      api: ref.read(deviceApiProvider),
      source: ref.read(usageSourceProvider),
      store: ref.read(keyValueStoreProvider),
    );
    switch (result.outcome) {
      case UsageSyncOutcome.sent:
        state = state.copyWith(access: true, today: result.today, lastSentAt: clock.now(), failed: false);
      case UsageSyncOutcome.noAccess:
        state = UsageState(access: false, busy: state.busy);
        ref.invalidate(selfDeviceProvider);
      case UsageSyncOutcome.paused:
        stop();
        ref.invalidate(selfDeviceProvider);
      case UsageSyncOutcome.unlinked:
        stop();
        await ref.read(childSessionProvider.notifier).unlinkedRemotely();
      case UsageSyncOutcome.failed:
        state = state.copyWith(failed: true);
      case UsageSyncOutcome.notAsked:
        stop();
    }
  }

  /// Opens Android's Usage Access screen. The app re-checks when the child comes back.
  Future<void> openSettings() => ref.read(usageSourceProvider).openSettings();

  /// The child pauses or resumes sharing app usage; a parent cannot change this.
  Future<void> setSharing({required bool share}) async {
    final session = ref.read(childSessionProvider).value;
    if (session == null) return;
    state = state.copyWith(busy: true);
    try {
      if (!share) stop();
      await ref
          .read(deviceApiProvider)
          .setSharing(session.deviceId, session.credential, Capability.appUsage, paused: !share);
      if (!share) state = UsageState(access: state.access, busy: true);
      ref.invalidate(selfDeviceProvider);
    } finally {
      state = state.copyWith(busy: false);
    }
  }
}
