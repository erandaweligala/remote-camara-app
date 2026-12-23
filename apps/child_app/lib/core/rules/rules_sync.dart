import 'dart:convert';

import 'package:fs_core/fs_core.dart';

import '../child_session.dart';
import '../device_api.dart';

/// Last rules read from the server, so reminders keep working while offline.
const rulesCacheKey = 'child.rules';

enum RulesFetchOutcome { fetched, cached, notAsked, unlinked }

typedef RulesFetch = ({RulesFetchOutcome outcome, DeviceRules? rules});

/// Reads the parent's rules for this phone. Falls back to the cached copy when the server can't be reached.
Future<RulesFetch> fetchRules({
  required PairedDevice session,
  required DeviceApi api,
  required KeyValueStore store,
}) async {
  if (!session.capabilities.contains(Capability.screenTimeRules)) {
    await store.delete(rulesCacheKey);
    return (outcome: RulesFetchOutcome.notAsked, rules: null);
  }
  try {
    final rules = await api.getRules(session.deviceId, session.credential);
    await store.write(rulesCacheKey, jsonEncode(rules.toJson()));
    return (outcome: RulesFetchOutcome.fetched, rules: rules);
  } on ApiException catch (e) {
    if (e.isUnauthorized) return (outcome: RulesFetchOutcome.unlinked, rules: null);
    if (e.statusCode == 409 || e.statusCode == 404) {
      await store.delete(rulesCacheKey);
      return (outcome: RulesFetchOutcome.notAsked, rules: null);
    }
    return (outcome: RulesFetchOutcome.cached, rules: await cachedRules(store));
  } on Object {
    return (outcome: RulesFetchOutcome.cached, rules: await cachedRules(store));
  }
}

Future<DeviceRules?> cachedRules(KeyValueStore store) async {
  final raw = await store.read(rulesCacheKey);
  if (raw == null) return null;
  try {
    return DeviceRules.fromJson(jsonDecode(raw) as Map<String, dynamic>);
  } on Object {
    return null;
  }
}
