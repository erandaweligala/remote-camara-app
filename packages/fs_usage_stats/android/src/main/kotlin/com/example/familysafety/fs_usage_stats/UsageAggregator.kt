package com.example.familysafety.fs_usage_stats

/**
 * Turns Android usage events into foreground time per app within one period. Pure Kotlin so it can be unit tested.
 *
 * Rules:
 * - An app is in the foreground from its first activity resumed until its last activity paused/stopped.
 * - Screen off and shutdown end every open session.
 * - Events before the period (a short look-back) only establish what was already open; time is clipped to the
 *   period, and a session still open at the end is counted until [UsageAggregator.aggregate]'s `until`.
 * - A pause with no matching resume is ignored (under-reporting is preferred to inventing time).
 */
object UsageAggregator {

    enum class Kind { FOREGROUND, BACKGROUND, SCREEN_OFF, SHUTDOWN }

    data class Event(val timeMillis: Long, val packageName: String?, val className: String?, val kind: Kind)

    /** @return milliseconds in the foreground per package within [periodStart, periodEnd), clipped to [until]. */
    fun aggregate(events: List<Event>, periodStart: Long, periodEnd: Long, until: Long): Map<String, Long> {
        val end = minOf(periodEnd, until)
        val totals = HashMap<String, Long>()
        if (end <= periodStart) return totals
        val openActivities = HashMap<String, MutableSet<String>>() // package -> open activity keys
        val sessionStart = HashMap<String, Long>()                  // package -> when its session began

        fun close(pkg: String, at: Long) {
            val start = sessionStart.remove(pkg) ?: return
            openActivities.remove(pkg)
            val from = maxOf(start, periodStart)
            val to = minOf(at, end)
            if (to > from) totals[pkg] = (totals[pkg] ?: 0L) + (to - from)
        }

        for (e in events.sortedBy { it.timeMillis }) {
            if (e.timeMillis >= end) break
            when (e.kind) {
                Kind.FOREGROUND -> {
                    val pkg = e.packageName ?: continue
                    openActivities.getOrPut(pkg) { HashSet() }.add(e.className ?: pkg)
                    sessionStart.putIfAbsent(pkg, e.timeMillis)
                }
                Kind.BACKGROUND -> {
                    val pkg = e.packageName ?: continue
                    val open = openActivities[pkg] ?: continue
                    open.remove(e.className ?: pkg)
                    if (open.isEmpty()) close(pkg, e.timeMillis)
                }
                Kind.SCREEN_OFF, Kind.SHUTDOWN -> sessionStart.keys.toList().forEach { close(it, e.timeMillis) }
            }
        }
        sessionStart.keys.toList().forEach { close(it, end) }
        return totals
    }

    /** Android `UsageEvents.Event` type codes (stable across versions). */
    fun kindOf(eventType: Int): Kind? = when (eventType) {
        1 -> Kind.FOREGROUND          // MOVE_TO_FOREGROUND / ACTIVITY_RESUMED
        2, 23 -> Kind.BACKGROUND      // MOVE_TO_BACKGROUND / ACTIVITY_PAUSED, ACTIVITY_STOPPED
        16 -> Kind.SCREEN_OFF         // SCREEN_NON_INTERACTIVE
        26 -> Kind.SHUTDOWN           // DEVICE_SHUTDOWN
        else -> null
    }
}
