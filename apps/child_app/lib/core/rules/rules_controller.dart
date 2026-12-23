import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:fs_core/fs_core.dart';

import '../child_session.dart';
import '../providers.dart';
import 'rules_sync.dart';

class RulesState {
  const RulesState({this.rules, this.loaded = false, this.offline = false, this.busy = false});

  final DeviceRules? rules;
  final bool loaded;

  /// Showing the last copy because the server couldn't be reached.
  final bool offline;
  final bool busy;

  RulesState copyWith({DeviceRules? rules, bool? loaded, bool? offline, bool? busy}) => RulesState(
    rules: rules ?? this.rules,
    loaded: loaded ?? this.loaded,
    offline: offline ?? this.offline,
    busy: busy ?? this.busy,
  );
}

final rulesControllerProvider = NotifierProvider<RulesController, RulesState>(RulesController.new);

/// Keeps the parent's rules on screen while the app is open: read at once, then every 15 minutes and whenever
/// the child comes back to the app.
class RulesController extends Notifier<RulesState> {
  static const interval = Duration(minutes: 15);
  Timer? _timer;

  @override
  RulesState build() {
    ref.onDispose(() => _timer?.cancel());
    return const RulesState();
  }

  void start() {
    if (_timer != null) return;
    _timer = Timer.periodic(interval, (_) => unawaited(refresh()));
    unawaited(refresh());
  }

  void stop() {
    _timer?.cancel();
    _timer = null;
  }

  Future<void> refresh() async {
    final session = ref.read(childSessionProvider).value;
    if (session == null) return stop();
    final r = await fetchRules(
      session: session,
      api: ref.read(deviceApiProvider),
      store: ref.read(keyValueStoreProvider),
    );
    switch (r.outcome) {
      case RulesFetchOutcome.fetched:
        state = RulesState(rules: r.rules, loaded: true, busy: state.busy);
      case RulesFetchOutcome.cached:
        state = RulesState(rules: r.rules, loaded: true, offline: true, busy: state.busy);
      case RulesFetchOutcome.notAsked:
        stop();
        state = const RulesState(loaded: true);
      case RulesFetchOutcome.unlinked:
        stop();
        await ref.read(childSessionProvider.notifier).unlinkedRemotely();
    }
  }

  /// The child turns reminders off or on. The parent sees this and gets no limit alerts while off.
  Future<void> setReminders({required bool on}) async {
    final session = ref.read(childSessionProvider).value;
    if (session == null) return;
    state = state.copyWith(busy: true);
    try {
      await ref
          .read(deviceApiProvider)
          .setSharing(session.deviceId, session.credential, Capability.screenTimeRules, paused: !on);
      ref.invalidate(selfDeviceProvider);
      await refresh();
    } finally {
      state = state.copyWith(busy: false);
    }
  }
}
