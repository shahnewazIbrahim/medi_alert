package com.shahnewaz.medi_alert

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.media.AudioAttributes
import android.media.Ringtone
import android.media.RingtoneManager
import android.net.Uri
import android.os.Build
import android.os.Handler
import android.os.IBinder
import android.os.Looper
import android.os.PowerManager
import android.os.VibrationEffect
import android.os.Vibrator
import android.os.VibratorManager

/**
 * Plays the user's chosen alarm tone on the alarm volume until the dose is
 * marked taken, snoozed, swiped away, or the ring time runs out.
 *
 * The app plays the tone itself instead of leaving it to the notification
 * channel, because many phones ignore a channel's custom sound.
 */
class AlarmRingService : Service() {
    companion object {
        private const val CHANNEL_ID = "medialert_ring"
        private const val EXTRA_ALARM = "alarm"

        /** Set while ringing, so the buttons can reach this service. */
        var instance: AlarmRingService? = null
            private set

        fun start(ctx: Context, alarm: MedAlarm) {
            val intent = Intent(ctx, AlarmRingService::class.java)
                .putExtra(EXTRA_ALARM, alarm.toJson())
            try {
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                    ctx.startForegroundService(intent)
                } else {
                    ctx.startService(intent)
                }
            } catch (e: Exception) {
                // The system refused to start the service: at least show it.
                ctx.getSystemService(NotificationManager::class.java)
                    .notify(alarm.id, buildNotification(ctx, alarm, ongoing = false))
            }
        }

        private fun ensureChannel(ctx: Context) {
            if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return
            val channel = NotificationChannel(
                CHANNEL_ID,
                "Medicine alarm",
                NotificationManager.IMPORTANCE_HIGH,
            ).apply {
                description = "Medicine reminders"
                // The service plays the sound and vibrates by itself.
                setSound(null, null)
                enableVibration(false)
                lockscreenVisibility = Notification.VISIBILITY_PUBLIC
            }
            ctx.getSystemService(NotificationManager::class.java)
                .createNotificationChannel(channel)
        }

        fun buildNotification(ctx: Context, alarm: MedAlarm, ongoing: Boolean): Notification {
            ensureChannel(ctx)

            val open = PendingIntent.getActivity(
                ctx,
                alarm.id,
                Intent(ctx, MainActivity::class.java)
                    .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP),
                PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
            )

            // The data URI keeps each alarm's button intents apart.
            fun action(name: String, code: Int): PendingIntent = PendingIntent.getBroadcast(
                ctx,
                code,
                Intent(ctx, AlarmActionReceiver::class.java)
                    .setAction(name)
                    .setData(Uri.parse("medialert://alarm/${alarm.id}"))
                    .putExtra(AlarmActionReceiver.EXTRA_ALARM, alarm.toJson()),
                PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
            )

            val builder = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                Notification.Builder(ctx, CHANNEL_ID)
            } else {
                @Suppress("DEPRECATION")
                Notification.Builder(ctx).setPriority(Notification.PRIORITY_MAX)
            }

            val text = if (alarm.dose.isEmpty()) alarm.name else "${alarm.name} - ${alarm.dose}"
            builder
                .setSmallIcon(ctx.applicationInfo.icon)
                .setContentTitle(if (alarm.isTest) "Test alarm" else "Medicine Reminder")
                .setContentText(text)
                .setCategory(Notification.CATEGORY_ALARM)
                .setVisibility(Notification.VISIBILITY_PUBLIC)
                .setContentIntent(open)
                .setFullScreenIntent(open, true)
                .setDeleteIntent(action(AlarmActionReceiver.ACTION_DISMISS, 0))
                .setOngoing(ongoing)
                .setAutoCancel(false)

            @Suppress("DEPRECATION")
            if (alarm.isTest) {
                builder.addAction(0, "Stop", action(AlarmActionReceiver.ACTION_DISMISS, 0))
            } else {
                builder.addAction(0, "Taken", action(AlarmActionReceiver.ACTION_TAKEN, 1))
                builder.addAction(
                    0,
                    "Snooze ${AlarmSettings.snoozeMinutes(ctx)} min",
                    action(AlarmActionReceiver.ACTION_SNOOZE, 2),
                )
            }
            return builder.build()
        }
    }

    private val handler = Handler(Looper.getMainLooper())
    private val active = LinkedHashMap<Int, MedAlarm>()
    private var foregroundId: Int? = null
    private var ringtone: Ringtone? = null
    private var vibrator: Vibrator? = null
    private var wakeLock: PowerManager.WakeLock? = null

    private val stopAfterTimeout = Runnable { timeOut() }
    private val keepLooping = object : Runnable {
        // Ringtone can only loop by itself from Android 9.
        override fun run() {
            ringtone?.let { if (!it.isPlaying) it.play() }
            handler.postDelayed(this, 1000)
        }
    }

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onCreate() {
        super.onCreate()
        instance = this
    }

    override fun onDestroy() {
        silence()
        instance = null
        super.onDestroy()
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        val alarm = MedAlarm.fromJson(intent?.getStringExtra(EXTRA_ALARM))
        if (alarm == null) {
            if (active.isEmpty()) stopSelf()
            return START_NOT_STICKY
        }

        active[alarm.id] = alarm
        val notification = buildNotification(this, alarm, ongoing = true)
        if (foregroundId == null) {
            goForeground(alarm.id, notification)
        } else {
            getSystemService(NotificationManager::class.java).notify(alarm.id, notification)
        }
        ring()
        return START_NOT_STICKY
    }

    private fun goForeground(id: Int, notification: Notification) {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            startForeground(id, notification, ServiceInfo.FOREGROUND_SERVICE_TYPE_MEDIA_PLAYBACK)
        } else {
            startForeground(id, notification)
        }
        foregroundId = id
    }

    /** An alarm was taken, snoozed or dismissed. */
    fun handled(id: Int) {
        if (active.remove(id) == null) return
        val manager = getSystemService(NotificationManager::class.java)

        if (active.isEmpty()) {
            silence()
            stopForegroundCompat()
            manager.cancel(id)
            stopSelf()
            return
        }

        if (id == foregroundId) {
            val next = active.values.first()
            goForeground(next.id, buildNotification(this, next, ongoing = true))
        }
        manager.cancel(id)
    }

    /** Dose marked as taken inside the app. */
    fun handledByNid(nid: Int) {
        active.values.filter { it.nid == nid }.forEach { handled(it.id) }
    }

    private fun ring() {
        if (ringtone?.isPlaying == true) return

        val minutes = AlarmSettings.ringMinutes(this)
        wakeLock = getSystemService(PowerManager::class.java)
            .newWakeLock(PowerManager.PARTIAL_WAKE_LOCK, "medialert:ring")
            .apply { acquire(minutes * 60_000L + 10_000L) }

        ringtone = openRingtone()?.apply {
            audioAttributes = AudioAttributes.Builder()
                .setUsage(AudioAttributes.USAGE_ALARM)
                .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
                .build()
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) isLooping = true
            play()
        }
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.P) handler.post(keepLooping)

        vibrate()
        handler.postDelayed(stopAfterTimeout, minutes * 60_000L)
    }

    private fun openRingtone(): Ringtone? {
        val chosen = AlarmSettings.soundUri(this)
            ?.let { RingtoneManager.getRingtone(this, it) }
        if (chosen != null) return chosen
        return AlarmSettings.defaultSoundUri(this)
            ?.let { RingtoneManager.getRingtone(this, it) }
    }

    private fun vibrate() {
        val v = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            getSystemService(VibratorManager::class.java).defaultVibrator
        } else {
            @Suppress("DEPRECATION")
            getSystemService(Vibrator::class.java)
        }
        vibrator = v
        val pattern = longArrayOf(0, 800, 800)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            v?.vibrate(VibrationEffect.createWaveform(pattern, 0))
        } else {
            @Suppress("DEPRECATION")
            v?.vibrate(pattern, 0)
        }
    }

    private fun silence() {
        handler.removeCallbacksAndMessages(null)
        ringtone?.stop()
        ringtone = null
        vibrator?.cancel()
        vibrator = null
        wakeLock?.let { if (it.isHeld) it.release() }
        wakeLock = null
    }

    /** Stop ringing but leave the reminders so the dose can still be marked. */
    private fun timeOut() {
        silence()
        stopForegroundCompat()
        val manager = getSystemService(NotificationManager::class.java)
        active.values.forEach {
            manager.notify(it.id, buildNotification(this, it, ongoing = false))
        }
        active.clear()
        stopSelf()
    }

    private fun stopForegroundCompat() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.N) {
            stopForeground(STOP_FOREGROUND_REMOVE)
        } else {
            @Suppress("DEPRECATION")
            stopForeground(true)
        }
        foregroundId = null
    }
}
