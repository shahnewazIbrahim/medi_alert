package com.shahnewaz.medi_alert

import android.content.Context
import android.content.Intent
import android.media.RingtoneManager
import android.net.Uri
import android.os.Build
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private val channelName = "medi_alert/alarm_sound"
    private val pickRequestCode = 4201
    private val prefsName = "alarm_sound_prefs"
    private var pendingResult: MethodChannel.Result? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, channelName)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "getSound" -> result.success(currentSound())
                    "pickSound" -> openPicker(result)
                    "getInt" -> {
                        val key = call.argument<String>("key")!!
                        val default = call.argument<Int>("default")!!
                        result.success(settings().getInt(key, default))
                    }
                    "setInt" -> {
                        val key = call.argument<String>("key")!!
                        val value = call.argument<Int>("value")!!
                        settings().edit().putInt(key, value).apply()
                        result.success(null)
                    }
                    else -> result.notImplemented()
                }
            }
    }

    private fun settings() =
        getSharedPreferences("app_settings", Context.MODE_PRIVATE)

    private fun defaultSoundUri(): Uri? {
        val types = intArrayOf(
            RingtoneManager.TYPE_ALARM,
            RingtoneManager.TYPE_RINGTONE,
            RingtoneManager.TYPE_NOTIFICATION,
        )
        for (type in types) {
            val uri = RingtoneManager.getActualDefaultRingtoneUri(this, type)
            if (uri != null) return uri
        }
        return null
    }

    private fun soundTitle(uri: Uri): String =
        RingtoneManager.getRingtone(this, uri)?.getTitle(this) ?: "Alarm"

    private fun currentSound(): Map<String, Any?>? {
        val prefs = getSharedPreferences(prefsName, Context.MODE_PRIVATE)
        val savedUri = prefs.getString("uri", null)
        val version = prefs.getInt("version", 0)
        val uri = savedUri?.let { Uri.parse(it) } ?: defaultSoundUri() ?: return null
        return mapOf(
            "uri" to uri.toString(),
            "title" to soundTitle(uri),
            "channelId" to "medialert_alarm_v$version",
        )
    }

    private fun openPicker(result: MethodChannel.Result) {
        if (pendingResult != null) {
            result.error("busy", "Sound picker already open", null)
            return
        }
        pendingResult = result
        val existing = currentSound()?.get("uri") as String?
        val intent = Intent(RingtoneManager.ACTION_RINGTONE_PICKER).apply {
            putExtra(RingtoneManager.EXTRA_RINGTONE_TYPE, RingtoneManager.TYPE_ALL)
            putExtra(RingtoneManager.EXTRA_RINGTONE_TITLE, "Select alarm sound")
            putExtra(RingtoneManager.EXTRA_RINGTONE_SHOW_SILENT, false)
            putExtra(RingtoneManager.EXTRA_RINGTONE_SHOW_DEFAULT, false)
            existing?.let {
                putExtra(RingtoneManager.EXTRA_RINGTONE_EXISTING_URI, Uri.parse(it))
            }
        }
        startActivityForResult(intent, pickRequestCode)
    }

    @Deprecated("Deprecated in Java")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode != pickRequestCode) return

        val result = pendingResult ?: return
        pendingResult = null

        val uri: Uri? = if (resultCode == RESULT_OK && data != null) {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                data.getParcelableExtra(RingtoneManager.EXTRA_RINGTONE_PICKED_URI, Uri::class.java)
            } else {
                @Suppress("DEPRECATION")
                data.getParcelableExtra(RingtoneManager.EXTRA_RINGTONE_PICKED_URI)
            }
        } else {
            null
        }

        if (uri == null) {
            result.success(null)
            return
        }

        // A notification channel's sound is fixed once created, so each new
        // sound gets a fresh channel id.
        val prefs = getSharedPreferences(prefsName, Context.MODE_PRIVATE)
        val version = prefs.getInt("version", 0) + 1
        prefs.edit().putString("uri", uri.toString()).putInt("version", version).apply()

        result.success(currentSound())
    }
}
