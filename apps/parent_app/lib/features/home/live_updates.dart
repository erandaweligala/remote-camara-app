import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/live_events.dart';
import '../../core/providers.dart';

/// Keeps the family's device data fresh: refetches on live events and after each reconnect, and falls back to
/// polling every [pollInterval] while the socket is down.
class LiveUpdates extends ConsumerStatefulWidget {
  const LiveUpdates({
    super.key,
    required this.familyId,
    required this.child,
    this.pollInterval = const Duration(seconds: 60),
  });

  final String familyId;
  final Widget child;
  final Duration pollInterval;

  @override
  ConsumerState<LiveUpdates> createState() => _LiveUpdatesState();
}

class _LiveUpdatesState extends ConsumerState<LiveUpdates> {
  late final LiveEventsClient _client;
  final _subs = <StreamSubscription<Object?>>[];
  Timer? _poll;

  @override
  void initState() {
    super.initState();
    _client = ref.read(liveEventsProvider);
    _subs
      ..add(
        _client.events.listen((e) {
          ref.invalidate(familyDevicesProvider(e.familyId));
          if (e.deviceId != null) {
            ref.invalidate(deviceProvider(e.deviceId!));
            ref.invalidate(usageProvider(e.deviceId!));
            ref.invalidate(rulesProvider(e.deviceId!));
          }
        }),
      )
      ..add(_client.resyncs.listen((_) => _refreshAll()));
    _client.follow(widget.familyId);
    _poll = Timer.periodic(widget.pollInterval, (_) {
      if (_client.state != LiveConnectionState.live) _refreshAll();
    });
  }

  @override
  void didUpdateWidget(LiveUpdates old) {
    super.didUpdateWidget(old);
    if (old.familyId != widget.familyId) _client.follow(widget.familyId);
  }

  void _refreshAll() {
    ref.invalidate(familyDevicesProvider(widget.familyId));
    ref.invalidate(deviceProvider);
    ref.invalidate(usageProvider);
    ref.invalidate(rulesProvider);
  }

  @override
  void dispose() {
    _poll?.cancel();
    for (final s in _subs) {
      s.cancel();
    }
    unawaited(_client.stop());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
