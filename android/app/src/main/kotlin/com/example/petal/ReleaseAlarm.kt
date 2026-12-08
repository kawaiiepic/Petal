package com.example.petal

import android.app.*
import android.content.*
import android.net.Uri
import android.os.Build
import org.json.JSONArray
import org.json.JSONObject

class ReleaseAlarm : BroadcastReceiver() {
    companion object {
        private const val KEY = "releaseSchedule"
        private const val CHANNEL = "release_days"

        private fun pending(context: Context, time: Long): PendingIntent {
            val intent = Intent(context, ReleaseAlarm::class.java)
                .setData(Uri.parse("petal-release://day/$time"))
            return PendingIntent.getBroadcast(context, 0, intent, PendingIntent.FLAG_IMMUTABLE)
        }

        fun save(context: Context, rows: List<Map<String, Any>>) {
            val prefs = context.getSharedPreferences(KEY, Context.MODE_PRIVATE)
            val old = JSONArray(prefs.getString(KEY, "[]"))
            val alarms = context.getSystemService(AlarmManager::class.java)
            val fresh = JSONArray()
            val times = mutableSetOf<Long>()
            for (row in rows) {
                val time = (row["time"] as? Number)?.toLong() ?: continue
                if (time <= System.currentTimeMillis()) continue
                if (row["body"] !is String) continue
                fresh.put(JSONObject(row))
                if (times.add(time)) {
                    alarms.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, time, pending(context, time))
                }
            }
            for (index in 0 until old.length()) {
                val time = old.getJSONObject(index).getLong("time")
                if (time !in times) alarms.cancel(pending(context, time))
            }
            prefs.edit().putString(KEY, fresh.toString()).apply()
        }
    }

    override fun onReceive(context: Context, intent: Intent) {
        val prefs = context.getSharedPreferences(KEY, Context.MODE_PRIVATE)
        val saved = JSONArray(prefs.getString(KEY, "[]"))
        val rows = (0 until saved.length()).map { saved.getJSONObject(it) }
        if (intent.action == Intent.ACTION_BOOT_COMPLETED) {
            save(context, rows.map { row -> row.keys().asSequence().associateWith { row.get(it) } })
            return
        }
        val time = intent.data?.lastPathSegment?.toLongOrNull() ?: return
        val manager = context.getSystemService(NotificationManager::class.java)
        if (!manager.areNotificationsEnabled()) return
        val builder = if (Build.VERSION.SDK_INT >= 26) {
            manager.createNotificationChannel(NotificationChannel(CHANNEL, "New releases", NotificationManager.IMPORTANCE_DEFAULT))
            Notification.Builder(context, CHANNEL)
        } else Notification.Builder(context)
        val open = PendingIntent.getActivity(context, 0, Intent(context, MainActivity::class.java),
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT)
        for (row in rows.filter { it.getLong("time") == time }) {
            val body = row.getString("body")
            manager.notify(row.optString("id", time.toString()), 1, builder.setSmallIcon(context.applicationInfo.icon)
                .setContentTitle(row.optString("title", "Released today")).setContentText(body)
                .setStyle(Notification.BigTextStyle().bigText(body))
                .setContentIntent(open).setAutoCancel(true).build())
        }
    }
}
