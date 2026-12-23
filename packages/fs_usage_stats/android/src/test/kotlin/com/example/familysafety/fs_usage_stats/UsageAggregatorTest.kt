package com.example.familysafety.fs_usage_stats

import com.example.familysafety.fs_usage_stats.UsageAggregator.Event
import com.example.familysafety.fs_usage_stats.UsageAggregator.Kind
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertTrue

class UsageAggregatorTest {

    private val min = 60_000L
    private val start = 1_000_000L * min
    private val end = start + 24 * 60 * min

    private fun fg(t: Long, pkg: String, cls: String = "$pkg.Main") = Event(t, pkg, cls, Kind.FOREGROUND)
    private fun bg(t: Long, pkg: String, cls: String = "$pkg.Main") = Event(t, pkg, cls, Kind.BACKGROUND)

    @Test
    fun sumsSessionsPerApp() {
        val totals = UsageAggregator.aggregate(
            listOf(
                fg(start + 10 * min, "video"), bg(start + 40 * min, "video"),
                fg(start + 40 * min, "chat"), bg(start + 45 * min, "chat"),
                fg(start + 60 * min, "video"), bg(start + 70 * min, "video"),
            ),
            start, end, end,
        )
        assertEquals(40 * min, totals["video"])
        assertEquals(5 * min, totals["chat"])
    }

    @Test
    fun sessionOpenBeforeThePeriodIsClipped() {
        val totals = UsageAggregator.aggregate(
            listOf(fg(start - 30 * min, "game"), bg(start + 15 * min, "game")),
            start, end, end,
        )
        assertEquals(15 * min, totals["game"])
    }

    @Test
    fun screenOffEndsSessions() {
        val totals = UsageAggregator.aggregate(
            listOf(fg(start, "video"), Event(start + 20 * min, null, null, Kind.SCREEN_OFF), bg(start + 90 * min, "video")),
            start, end, end,
        )
        assertEquals(20 * min, totals["video"])
    }

    @Test
    fun switchingActivitiesInsideOneAppKeepsItInTheForeground() {
        val totals = UsageAggregator.aggregate(
            listOf(
                fg(start, "shop", "A"),
                fg(start + 5 * min, "shop", "B"), // B opens over A
                bg(start + 6 * min, "shop", "A"),
                bg(start + 30 * min, "shop", "B"),
            ),
            start, end, end,
        )
        assertEquals(30 * min, totals["shop"])
    }

    @Test
    fun openSessionCountsUntilNowAndNeverIntoTheFuture() {
        val now = start + 50 * min
        val totals = UsageAggregator.aggregate(listOf(fg(start + 20 * min, "video")), start, end, now)
        assertEquals(30 * min, totals["video"])
    }

    @Test
    fun pauseWithoutResumeIsIgnored() {
        val totals = UsageAggregator.aggregate(listOf(bg(start + 20 * min, "video")), start, end, end)
        assertTrue(totals.isEmpty())
    }

    @Test
    fun timeAfterThePeriodIsNotCounted() {
        val totals = UsageAggregator.aggregate(
            listOf(fg(end - 10 * min, "video"), bg(end + 50 * min, "video")),
            start, end, end + 60 * min,
        )
        assertEquals(10 * min, totals["video"])
    }

    @Test
    fun mapsAndroidEventTypes() {
        assertEquals(Kind.FOREGROUND, UsageAggregator.kindOf(1))
        assertEquals(Kind.BACKGROUND, UsageAggregator.kindOf(2))
        assertEquals(Kind.BACKGROUND, UsageAggregator.kindOf(23))
        assertEquals(Kind.SCREEN_OFF, UsageAggregator.kindOf(16))
        assertEquals(Kind.SHUTDOWN, UsageAggregator.kindOf(26))
        assertEquals(null, UsageAggregator.kindOf(7))
    }
}
