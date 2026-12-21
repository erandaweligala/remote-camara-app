/// "just now", "5 min ago", "3 h ago", "2 days ago".
String timeAgo(DateTime time, {DateTime? now}) {
  final diff = (now ?? DateTime.now()).difference(time);
  if (diff.inSeconds < 60) return 'just now';
  if (diff.inMinutes < 60) return '${diff.inMinutes} min ago';
  if (diff.inHours < 24) return '${diff.inHours} h ago';
  final days = diff.inDays;
  return days == 1 ? '1 day ago' : '$days days ago';
}

/// Data older than [threshold] must never be presented as live (spec §9.4).
bool isStale(DateTime? time, {Duration threshold = const Duration(minutes: 5), DateTime? now}) {
  if (time == null) return true;
  return (now ?? DateTime.now()).difference(time) > threshold;
}

/// mm:ss countdown, clamped at zero.
String countdown(Duration remaining) {
  final r = remaining.isNegative ? Duration.zero : remaining;
  final m = r.inMinutes.toString().padLeft(2, '0');
  final s = (r.inSeconds % 60).toString().padLeft(2, '0');
  return '$m:$s';
}
