package com.shahnewaz.medi_alert

import android.app.AlarmManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.os.Build

/** Keeps the list of alarms and arms them with the system AlarmManager. */
object AlarmScheduler {
    const val ACTION_RING = "com.shahnewaz.medi_alert.RING"
    const val EXTRA_ID = "alarm_id"
    private const val PREFS = "native_alarms"

    private fun prefs(ctx: Context) = ctx.getSharedPreferences(PREFS, Context.MODE_PRIVATE)

    fun get(ctx: Context, id: Int): MedAlarm? =
        MedAlarm.fromJson(prefs(ctx).getString(id.toString(), null))

    private fun all(ctx: Context): List<MedAlarm> =
        prefs(ctx).all.values.mapNotNull { MedAlarm.fromJson(it as? String) }

    fun schedule(ctx: Context, alarm: MedAlarm) {
        prefs(ctx).edit().putString(alarm.id.toString(), alarm.toJson()).commit()
        arm(ctx, alarm)
    }

    fun cancel(ctx: Context, id: Int) {
        ctx.getSystemService(AlarmManager::class.java).cancel(ringIntent(ctx, id))
        remove(ctx, id)
    }

    fun remove(ctx: Context, id: Int) {
        prefs(ctx).edit().remove(id.toString()).commit()
    }

    /** After a reboot, an app update or a clock change. */
    fun rearmAll(ctx: Context) {
        all(ctx).forEach { arm(ctx, it) }
    }

    fun snooze(ctx: Context, alarm: MedAlarm, minutes: Int) {
        val id = -((System.currentTimeMillis() / 1000) % 1_000_000_000).toInt() - 1
        schedule(
            ctx,
            alarm.copy(
                id = id,
                daily = false,
                at = System.currentTimeMillis() + minutes * 60_000L,
            ),
        )
    }

    fun arm(ctx: Context, alarm: MedAlarm) {
        val trigger = alarm.nextTrigger()
        if (!alarm.daily && trigger <= System.currentTimeMillis()) {
            remove(ctx, alarm.id)
            return
        }

        val manager = ctx.getSystemService(AlarmManager::class.java)
        val ring = ringIntent(ctx, alarm.id)
        val canExact = Build.VERSION.SDK_INT < Build.VERSION_CODES.S ||
            manager.canScheduleExactAlarms()

        if (canExact) {
            // Alarm-clock alarms fire on time even in deep sleep.
            val show = PendingIntent.getActivity(
                ctx,
                alarm.id,
                Intent(ctx, MainActivity::class.java),
                PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
            )
            manager.setAlarmClock(AlarmManager.AlarmClockInfo(trigger, show), ring)
        } else {
            manager.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, trigger, ring)
        }
    }

    private fun ringIntent(ctx: Context, id: Int): PendingIntent = PendingIntent.getBroadcast(
        ctx,
        id,
        Intent(ctx, AlarmReceiver::class.java)
            .setAction(ACTION_RING)
            .putExtra(EXTRA_ID, id),
        PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
    )
}
