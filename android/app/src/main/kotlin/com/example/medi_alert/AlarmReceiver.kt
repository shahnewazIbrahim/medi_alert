package com.shahnewaz.medi_alert

import android.app.NotificationManager
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent

/** Rings an alarm when it is due, and re-arms all alarms after a reboot. */
class AlarmReceiver : BroadcastReceiver() {
    override fun onReceive(ctx: Context, intent: Intent) {
        if (intent.action != AlarmScheduler.ACTION_RING) {
            AlarmScheduler.rearmAll(ctx)
            return
        }

        val id = intent.getIntExtra(AlarmScheduler.EXTRA_ID, 0)
        val alarm = AlarmScheduler.get(ctx, id) ?: return
        if (alarm.daily) {
            AlarmScheduler.arm(ctx, alarm) // tomorrow
        } else {
            AlarmScheduler.remove(ctx, id)
        }
        AlarmRingService.start(ctx, alarm)
    }
}

/** Handles the Taken / Snooze buttons and swiping the alarm away. */
class AlarmActionReceiver : BroadcastReceiver() {
    companion object {
        const val ACTION_TAKEN = "com.shahnewaz.medi_alert.TAKEN"
        const val ACTION_SNOOZE = "com.shahnewaz.medi_alert.SNOOZE"
        const val ACTION_DISMISS = "com.shahnewaz.medi_alert.DISMISS"
        const val EXTRA_ALARM = "alarm"
    }

    override fun onReceive(ctx: Context, intent: Intent) {
        val alarm = MedAlarm.fromJson(intent.getStringExtra(EXTRA_ALARM)) ?: return

        if (!alarm.isTest) {
            when (intent.action) {
                ACTION_TAKEN -> PendingDoses.add(ctx, alarm)
                ACTION_SNOOZE ->
                    AlarmScheduler.snooze(ctx, alarm, AlarmSettings.snoozeMinutes(ctx))
            }
        }

        ctx.getSystemService(NotificationManager::class.java).cancel(alarm.id)
        AlarmRingService.instance?.handled(alarm.id)
    }
}
