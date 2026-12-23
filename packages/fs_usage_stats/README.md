# fs_usage_stats

Android-only plugin used by the child app. It reads **aggregated** foreground time per app from
`UsageStatsManager`, only after the child has granted *Usage Access* in Android settings (the app opens that
settings screen; it never bypasses it). Totals are computed on the phone (`UsageAggregator`); raw events never
leave the device.

Not every Android version or manufacturer reports every activity, so totals can differ slightly from the phone's
own Digital Wellbeing screen.

Kotlin unit tests: `cd apps/child_app/android && ./gradlew :fs_usage_stats:testDebugUnitTest`.
