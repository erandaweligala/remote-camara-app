import 'dart:convert';

import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:fs_core/fs_core.dart';

/// Reminders already shown, so each is shown once per day (or per downtime window).
const remindersShownKey = 'child.remindersShown';

/// Minutes before the limit when "almost reached" is shown.
const limitSoonMinutes = 10;

enum ReminderKind { limitSoon, limitReached, downtime }

class Reminder {
  const Reminder(this.kind, this.title, this.body);

  final ReminderKind kind;
  final String title;
  final String body;

  @override
  String toString() => 'Reminder($kind, $title)';
}

/// Reminders due at [now] (the phone's local time) that were not shown yet. [todaySeconds] is today's app usage
/// when the child shares it with Usage Access on; without it only downtime reminders are possible.
/// Records what it returns as shown.
Future<List<Reminder>> dueReminders({
  required DeviceRules rules,
  required DateTime now,
  required KeyValueStore store,
  int? todaySeconds,
}) async {
  if (rules.paused) return const [];
  final today = DateTime(now.year, now.month, now.day);
  final yesterday = DateTime(now.year, now.month, now.day - 1);
  final shown = <String>{
    for (final k in await _readShown(store))
      // Keep only today's and yesterday's keys (an overnight window started yesterday).
      if (k.startsWith(isoDate(today)) || k.startsWith(isoDate(yesterday))) k,
  };
  final due = <Reminder>[];
  void add(String key, Reminder r) {
    if (shown.add(key)) due.add(r);
  }

  final limit = rules.activeLimitMinutes;
  if (limit != null && todaySeconds != null) {
    final limitSeconds = limit * 60;
    if (todaySeconds >= limitSeconds) {
      add(
        '${isoDate(today)}:limitReached',
        Reminder(
          ReminderKind.limitReached,
          "Today's screen time is up",
          'You have used ${durationText(todaySeconds)} of the ${durationText(limitSeconds)} your parent set for '
              "today. Time for a break. Family Safety doesn't lock apps; it's up to you.",
        ),
      );
    } else if (limit >= 30 && todaySeconds >= limitSeconds - limitSoonMinutes * 60) {
      add(
        '${isoDate(today)}:limitSoon',
        Reminder(
          ReminderKind.limitSoon,
          'Screen time almost up',
          'About ${durationText(limitSeconds - todaySeconds)} left of the ${durationText(limitSeconds)} your parent '
              'set for today.',
        ),
      );
    }
  }

  final window = rules.downtimeAt(now);
  if (window != null) {
    final startedToday = now.weekday == window.dayOfWeek && now.hour * 60 + now.minute >= window.start;
    final startDate = startedToday ? today : yesterday;
    add(
      '${isoDate(startDate)}:downtime@${window.dayOfWeek}-${window.start}',
      Reminder(
        ReminderKind.downtime,
        'Downtime until ${timeOfDayText(window.end)}',
        "Your parent asked for a break from the phone now. Family Safety doesn't lock apps; it's up to you.",
      ),
    );
  }

  if (due.isNotEmpty) await store.write(remindersShownKey, jsonEncode(shown.toList()));
  return due;
}

Future<List<String>> _readShown(KeyValueStore store) async {
  final raw = await store.read(remindersShownKey);
  if (raw == null) return const [];
  try {
    return (jsonDecode(raw) as List<dynamic>).cast<String>();
  } on Object {
    return const [];
  }
}

/// Shows a reminder as an ordinary notification on the phone.
abstract interface class RuleNotifier {
  Future<void> remind(Reminder reminder);
}

class LocalRuleNotifier implements RuleNotifier {
  LocalRuleNotifier({FlutterLocalNotificationsPlugin? plugin}) : _plugin = plugin ?? FlutterLocalNotificationsPlugin();

  static const _channel = AndroidNotificationDetails(
    'screen_time_reminders',
    'Screen-time reminders',
    channelDescription: 'Reminders about the daily limit and downtime your parent set.',
    importance: Importance.defaultImportance,
    priority: Priority.defaultPriority,
    icon: '@mipmap/ic_launcher',
  );

  final FlutterLocalNotificationsPlugin _plugin;
  bool _ready = false;

  @override
  Future<void> remind(Reminder reminder) async {
    if (!_ready) {
      await _plugin.initialize(
        settings: const InitializationSettings(android: AndroidInitializationSettings('@mipmap/ic_launcher')),
      );
      _ready = true;
    }
    await _plugin.show(
      id: 4200 + reminder.kind.index,
      title: reminder.title,
      body: reminder.body,
      notificationDetails: const NotificationDetails(android: _channel),
    );
  }
}
