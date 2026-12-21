import 'dart:async';

import 'package:clock/clock.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:fs_core/fs_core.dart';

import 'background/background_reporting.dart';
import 'child_session.dart';
import 'providers.dart';
import 'status_signals.dart';

class ReporterState {
  const ReporterState({this.status, this.lastSentAt, this.lastReading, this.failed = false, this.busy = false});

  /// What the parent sees, as returned by the server after the last call.
  final DeviceLiveStatus? status;
  final DateTime? lastSentAt;
  final StatusReading? lastReading;
  final bool failed;
  final bool busy;

  ReporterState copyWith({
    DeviceLiveStatus? status,
    DateTime? lastSentAt,
    StatusReading? lastReading,
    bool? failed,
    bool? busy,
  }) => ReporterState(
    status: status ?? this.status,
    lastSentAt: lastSentAt ?? this.lastSentAt,
    lastReading: lastReading ?? this.lastReading,
    failed: failed ?? this.failed,
    busy: busy ?? this.busy,
  );
}

final statusReporterProvider = NotifierProvider<StatusReporter, ReporterState>(StatusReporter.new);

/// Sends battery and network status while the app is in the foreground and the child has not paused sharing.
/// Background reporting is a separate, later step; the home screen says so.
class StatusReporter extends Notifier<ReporterState> {
  Timer? _timer;
  Duration _interval = const Duration(seconds: 60);

  @override
  ReporterState build() {
    ref.onDispose(() => _timer?.cancel());
    return const ReporterState();
  }

  bool get running => _timer != null;

  /// Starts (or keeps) reporting. Sends one reading at once, then every heartbeat interval.
  void start() {
    if (_timer != null) return;
    _timer = Timer.periodic(_interval, (_) => unawaited(sendNow()));
    unawaited(sendNow());
  }

  void stop() {
    _timer?.cancel();
    _timer = null;
  }

  Future<void> sendNow() async {
    final session = ref.read(childSessionProvider).value;
    if (session == null) return stop();
    try {
      final reading = await ref.read(statusSignalsProvider).read();
      final status = await ref.read(deviceApiProvider).sendStatus(session.deviceId, session.credential, reading);
      state = state.copyWith(status: status, lastSentAt: clock.now(), lastReading: reading, failed: false);
      _adoptInterval(status.heartbeatInterval);
    } on ApiException catch (e) {
      if (e.isUnauthorized) {
        stop();
        await ref.read(childSessionProvider.notifier).unlinkedRemotely();
      } else if (e.statusCode == 409) {
        // Paused (possibly from another screen) or not confirmed yet: stop and let the screen re-read.
        stop();
        ref.invalidate(selfDeviceProvider);
      } else {
        state = state.copyWith(failed: true); // keep the timer: the next tick retries
      }
    } on Object {
      state = state.copyWith(failed: true);
    }
  }

  /// The child turns status sharing off or on. Works without the parent and takes effect at once.
  Future<void> setSharing({required bool share}) async {
    final session = ref.read(childSessionProvider).value;
    if (session == null) return;
    state = state.copyWith(busy: true);
    try {
      if (!share) {
        stop();
        await ref.read(backgroundReportingProvider.notifier).stopLocally(); // a pause stops everything
      }
      final status = await ref
          .read(deviceApiProvider)
          .setSharing(session.deviceId, session.credential, Capability.deviceStatus, paused: !share);
      state = ReporterState(status: status, lastSentAt: share ? state.lastSentAt : null);
      ref.invalidate(selfDeviceProvider);
      if (share) start();
    } finally {
      state = state.copyWith(busy: false);
    }
  }

  void _adoptInterval(Duration interval) {
    if (interval == _interval || interval < const Duration(seconds: 15)) return;
    _interval = interval;
    if (_timer != null) {
      _timer!.cancel();
      _timer = Timer.periodic(_interval, (_) => unawaited(sendNow()));
    }
  }
}
