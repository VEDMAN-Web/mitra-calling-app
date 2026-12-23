package com.example.mitra_partner_app

import android.content.Context
import android.media.AudioAttributes
import android.media.AudioManager
import android.media.MediaPlayer
import android.media.RingtoneManager
import android.net.Uri
import android.os.Build
import android.os.SystemClock
import android.os.VibrationEffect
import android.os.Vibrator
import android.os.VibratorManager
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    companion object {
        private const val SOUND_CHANNEL = "com.crushcall.partner/sound"
        private const val NOTIFICATION_DEBOUNCE_MS = 500L
    }

    private var ringtonePlayer: MediaPlayer? = null
    private var notificationPlayer: MediaPlayer? = null
    private var lastNotificationAtMs: Long = 0L

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, SOUND_CHANNEL)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "startRingtone" -> {
                        startRingtone()
                        result.success(null)
                    }
                    "stopRingtone" -> {
                        stopRingtone()
                        result.success(null)
                    }
                    "playNotificationTone" -> {
                        playNotificationTone()
                        result.success(null)
                    }
                    else -> result.notImplemented()
                }
            }
    }

    private fun audioManager(): AudioManager? =
        applicationContext.getSystemService(Context.AUDIO_SERVICE) as? AudioManager

    @Suppress("DEPRECATION")
    private fun vibrator(): Vibrator? =
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            (applicationContext.getSystemService(Context.VIBRATOR_MANAGER_SERVICE) as? VibratorManager)
                ?.defaultVibrator
        } else {
            applicationContext.getSystemService(Context.VIBRATOR_SERVICE) as? Vibrator
        }

    private fun startRingtone() {
        stopRingtone()
        val am = audioManager()
        val ringerMode = am?.ringerMode ?: AudioManager.RINGER_MODE_NORMAL

        if (ringerMode == AudioManager.RINGER_MODE_NORMAL) {
            val uri: Uri? = RingtoneManager.getDefaultUri(RingtoneManager.TYPE_RINGTONE)
                ?: RingtoneManager.getDefaultUri(RingtoneManager.TYPE_NOTIFICATION)
                ?: RingtoneManager.getDefaultUri(RingtoneManager.TYPE_ALARM)
            if (uri != null) {
                try {
                    val player = MediaPlayer().apply {
                        setAudioAttributes(
                            AudioAttributes.Builder()
                                .setUsage(AudioAttributes.USAGE_NOTIFICATION_RINGTONE)
                                .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
                                .build()
                        )
                        isLooping = true
                        setDataSource(applicationContext, uri)
                        prepare()
                        start()
                    }
                    ringtonePlayer = player
                } catch (_: Exception) {
                    stopRingtonePlayer()
                }
            }
        }

        if (ringerMode != AudioManager.RINGER_MODE_SILENT) {
            try {
                val vib = vibrator()
                if (vib?.hasVibrator() == true) {
                    val pattern = longArrayOf(0, 700, 700)
                    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                        vib.vibrate(VibrationEffect.createWaveform(pattern, 0))
                    } else {
                        @Suppress("DEPRECATION")
                        vib.vibrate(pattern, 0)
                    }
                }
            } catch (_: Exception) {
            }
        }
    }

    private fun stopRingtone() {
        stopRingtonePlayer()
        try {
            vibrator()?.cancel()
        } catch (_: Exception) {
        }
    }

    private fun stopRingtonePlayer() {
        val player = ringtonePlayer
        ringtonePlayer = null
        if (player != null) {
            try {
                if (player.isPlaying) player.stop()
            } catch (_: Exception) {
            }
            try {
                player.release()
            } catch (_: Exception) {
            }
        }
    }

    private fun playNotificationTone() {
        val now = SystemClock.elapsedRealtime()
        if (now - lastNotificationAtMs < NOTIFICATION_DEBOUNCE_MS) return
        lastNotificationAtMs = now

        val am = audioManager()
        val ringerMode = am?.ringerMode ?: AudioManager.RINGER_MODE_NORMAL

        if (ringerMode == AudioManager.RINGER_MODE_NORMAL) {
            val uri: Uri? = RingtoneManager.getDefaultUri(RingtoneManager.TYPE_NOTIFICATION)
                ?: RingtoneManager.getDefaultUri(RingtoneManager.TYPE_RINGTONE)
            if (uri != null) {
                releaseNotificationPlayer(notificationPlayer)
                try {
                    val player = MediaPlayer().apply {
                        setAudioAttributes(
                            AudioAttributes.Builder()
                                .setUsage(AudioAttributes.USAGE_NOTIFICATION)
                                .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
                                .build()
                        )
                        isLooping = false
                        setOnCompletionListener { mp -> releaseNotificationPlayer(mp) }
                        setOnErrorListener { mp, _, _ ->
                            releaseNotificationPlayer(mp)
                            true
                        }
                        setDataSource(applicationContext, uri)
                        prepare()
                        start()
                    }
                    notificationPlayer = player
                } catch (_: Exception) {
                    releaseNotificationPlayer(notificationPlayer)
                }
            }
        } else if (ringerMode == AudioManager.RINGER_MODE_VIBRATE) {
            try {
                val vib = vibrator()
                if (vib?.hasVibrator() == true) {
                    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                        vib.vibrate(VibrationEffect.createOneShot(180, VibrationEffect.DEFAULT_AMPLITUDE))
                    } else {
                        @Suppress("DEPRECATION")
                        vib.vibrate(180)
                    }
                }
            } catch (_: Exception) {
            }
        }
    }

    private fun releaseNotificationPlayer(player: MediaPlayer?) {
        if (player == null) return
        if (notificationPlayer === player) {
            notificationPlayer = null
        }
        try {
            if (player.isPlaying) player.stop()
        } catch (_: Exception) {
        }
        try {
            player.release()
        } catch (_: Exception) {
        }
    }

    override fun onDestroy() {
        stopRingtone()
        releaseNotificationPlayer(notificationPlayer)
        super.onDestroy()
    }
}
