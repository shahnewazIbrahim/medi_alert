package com.shahnewaz.medi_alert

import android.content.Context
import android.media.RingtoneManager
import android.net.Uri
import org.json.JSONArray
import org.json.JSONObject
import java.util.Calendar

/** One scheduled medicine alarm. */
data class MedAlarm(
    /** Alarm id, also used as the notification id. */
    val id: Int,
    /** The reminder's notification id, used to log a dose as taken. 0 = test. */
    val nid: Int,
    val name: String,
    val dose: String,
    val daily: Boolean,
    val hour: Int,
    val minute: Int,
    /** Time of a one-off alarm in millis. Unused for daily alarms. */
    val at: Long,
) {
    val isTest get() = nid == 0

    fun nextTrigger(now: Long = System.currentTimeMillis()): Long {
        if (!daily) return at
        val cal = Calendar.getInstance().apply {
            timeInMillis = now
            set(Calendar.HOUR_OF_DAY, hour)
            set(Calendar.MINUTE, minute)
            set(Calendar.SECOND, 0)
            set(Calendar.MILLISECOND, 0)
        }
        if (cal.timeInMillis <= now) cal.add(Calendar.DAY_OF_YEAR, 1)
        return cal.timeInMillis
    }

    fun toJson(): String = JSONObject()
        .put("id", id)
        .put("nid", nid)
        .put("name", name)
        .put("dose", dose)
        .put("daily", daily)
        .put("hour", hour)
        .put("minute", minute)
        .put("at", at)
        .toString()

    companion object {
        fun fromJson(raw: String?): MedAlarm? {
            if (raw == null) return null
            return try {
                val o = JSONObject(raw)
                MedAlarm(
                    id = o.getInt("id"),
                    nid = o.optInt("nid", 0),
                    name = o.optString("name"),
                    dose = o.optString("dose"),
                    daily = o.optBoolean("daily"),
                    hour = o.optInt("hour"),
                    minute = o.optInt("minute"),
                    at = o.optLong("at"),
                )
            } catch (e: Exception) {
                null
            }
        }
    }
}

/** Settings the app's Dart side writes through the method channel. */
object AlarmSettings {
    private const val SOUND_PREFS = "alarm_sound_prefs"
    private const val APP_PREFS = "app_settings"

    fun ringMinutes(ctx: Context) =
        ctx.getSharedPreferences(APP_PREFS, Context.MODE_PRIVATE).getInt("ring_minutes", 3)

    fun snoozeMinutes(ctx: Context) =
        ctx.getSharedPreferences(APP_PREFS, Context.MODE_PRIVATE).getInt("snooze_minutes", 10)

    /** The tone the user picked, or the phone's default alarm tone. */
    fun soundUri(ctx: Context): Uri? {
        val saved = ctx.getSharedPreferences(SOUND_PREFS, Context.MODE_PRIVATE)
            .getString("uri", null)
        return saved?.let { Uri.parse(it) } ?: defaultSoundUri(ctx)
    }

    fun defaultSoundUri(ctx: Context): Uri? {
        val types = intArrayOf(
            RingtoneManager.TYPE_ALARM,
            RingtoneManager.TYPE_RINGTONE,
            RingtoneManager.TYPE_NOTIFICATION,
        )
        for (type in types) {
            val uri = RingtoneManager.getActualDefaultRingtoneUri(ctx, type)
            if (uri != null) return uri
        }
        return null
    }
}

/**
 * Doses marked "Taken" from the notification while the app was closed. The
 * Dart side collects them into its own store the next time it runs.
 */
object PendingDoses {
    private const val PREFS = "pending_doses"
    private const val KEY = "list"

    fun add(ctx: Context, alarm: MedAlarm) {
        val prefs = ctx.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
        val list = JSONArray(prefs.getString(KEY, "[]"))
        list.put(
            JSONObject()
                .put("name", alarm.name)
                .put("dose", alarm.dose)
                .put("nid", alarm.nid)
                .put("taken_at", System.currentTimeMillis())
        )
        prefs.edit().putString(KEY, list.toString()).commit()
    }

    fun takeAll(ctx: Context): List<Map<String, Any>> {
        val prefs = ctx.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
        val list = JSONArray(prefs.getString(KEY, "[]"))
        prefs.edit().remove(KEY).commit()
        return (0 until list.length()).map { i ->
            val o = list.getJSONObject(i)
            mapOf(
                "name" to o.optString("name"),
                "dose" to o.optString("dose"),
                "nid" to o.optInt("nid"),
                "taken_at" to o.optLong("taken_at"),
            )
        }
    }
}
