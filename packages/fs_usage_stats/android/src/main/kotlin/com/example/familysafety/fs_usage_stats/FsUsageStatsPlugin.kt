package com.example.familysafety.fs_usage_stats

import android.app.AppOpsManager
import android.app.usage.UsageEvents
import android.app.usage.UsageStatsManager
import android.content.ActivityNotFoundException
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.os.Process
import android.provider.Settings
import io.flutter.embedding.engine.plugins.FlutterPlugin
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.util.concurrent.Executors

/**
 * Usage Access check, a shortcut to Android's Usage Access settings, and per-app foreground totals for a period.
 * Registered in every Flutter engine (including the WorkManager background engine).
 */
class FsUsageStatsPlugin : FlutterPlugin, MethodChannel.MethodCallHandler {

    private lateinit var channel: MethodChannel
    private lateinit var context: Context
    private val worker = Executors.newSingleThreadExecutor()

    override fun onAttachedToEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        context = binding.applicationContext
        channel = MethodChannel(binding.binaryMessenger, "fs_usage_stats")
        channel.setMethodCallHandler(this)
    }

    override fun onDetachedFromEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        channel.setMethodCallHandler(null)
        worker.shutdown()
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "hasAccess" -> result.success(hasAccess())
            "timeZone" -> result.success(java.util.TimeZone.getDefault().id)
            "openSettings" -> {
                openSettings()
                result.success(null)
            }
            "usageBetween" -> {
                val start = (call.argument<Number>("startMillis") ?: return result.error("BAD_ARGS", null, null)).toLong()
                val end = (call.argument<Number>("endMillis") ?: return result.error("BAD_ARGS", null, null)).toLong()
                if (!hasAccess()) return result.error("NO_ACCESS", "Usage Access is not granted", null)
                val main = android.os.Handler(android.os.Looper.getMainLooper())
                worker.execute {
                    try {
                        val rows = usageBetween(start, end)
                        main.post { result.success(rows) }
                    } catch (e: SecurityException) {
                        main.post { result.error("NO_ACCESS", "Usage Access is not granted", null) }
                    } catch (e: Exception) {
                        main.post { result.error("FAILED", e.javaClass.simpleName, null) }
                    }
                }
            }
            else -> result.notImplemented()
        }
    }

    private fun hasAccess(): Boolean {
        val appOps = context.getSystemService(Context.APP_OPS_SERVICE) as AppOpsManager
        val mode = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            appOps.unsafeCheckOpNoThrow(AppOpsManager.OPSTR_GET_USAGE_STATS, Process.myUid(), context.packageName)
        } else {
            @Suppress("DEPRECATION")
            appOps.checkOpNoThrow(AppOpsManager.OPSTR_GET_USAGE_STATS, Process.myUid(), context.packageName)
        }
        return if (mode == AppOpsManager.MODE_DEFAULT) {
            context.checkCallingOrSelfPermission(android.Manifest.permission.PACKAGE_USAGE_STATS) ==
                PackageManager.PERMISSION_GRANTED
        } else {
            mode == AppOpsManager.MODE_ALLOWED
        }
    }

    private fun openSettings() {
        val direct = Intent(Settings.ACTION_USAGE_ACCESS_SETTINGS, Uri.parse("package:${context.packageName}"))
            .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        try {
            context.startActivity(direct) // some Android versions open this app's entry directly
        } catch (e: ActivityNotFoundException) {
            context.startActivity(Intent(Settings.ACTION_USAGE_ACCESS_SETTINGS).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
        }
    }

    private fun usageBetween(start: Long, end: Long): List<Map<String, Any>> {
        val manager = context.getSystemService(Context.USAGE_STATS_SERVICE) as UsageStatsManager
        val now = System.currentTimeMillis()
        val queryEnd = minOf(end, now)
        if (queryEnd <= start) return emptyList()
        val events = ArrayList<UsageAggregator.Event>()
        val raw = manager.queryEvents(start - LOOK_BACK_MILLIS, queryEnd)
        val e = UsageEvents.Event()
        while (raw.hasNextEvent()) {
            raw.getNextEvent(e)
            val kind = UsageAggregator.kindOf(e.eventType) ?: continue
            events.add(UsageAggregator.Event(e.timeStamp, e.packageName, e.className, kind))
        }
        val totals = UsageAggregator.aggregate(events, start, end, now)

        val pm = context.packageManager
        val home = homePackages(pm)
        return totals.entries
            .filter { (pkg, millis) -> millis >= 1000 && pkg !in home && pm.getLaunchIntentForPackage(pkg) != null }
            .sortedByDescending { it.value }
            .map { (pkg, millis) -> mapOf("packageName" to pkg, "label" to label(pm, pkg), "foregroundSeconds" to millis / 1000) }
    }

    /** The home screen is not an app the child "uses"; it is left out of the totals. */
    private fun homePackages(pm: PackageManager): Set<String> =
        pm.queryIntentActivities(Intent(Intent.ACTION_MAIN).addCategory(Intent.CATEGORY_HOME), 0)
            .mapNotNull { it.activityInfo?.packageName }
            .toSet()

    private fun label(pm: PackageManager, pkg: String): String = try {
        pm.getApplicationLabel(pm.getApplicationInfo(pkg, 0)).toString()
    } catch (e: PackageManager.NameNotFoundException) {
        pkg
    }

    private companion object {
        /** Long enough to see an app that was already open when the period started. */
        const val LOOK_BACK_MILLIS = 6L * 60 * 60 * 1000
    }
}
