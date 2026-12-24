package com.example.mitra_partner_app

import android.content.Context
import android.content.Intent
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
import android.util.Log
import androidx.core.content.pm.PackageInfoCompat
import com.facebook.FacebookSdk
import com.facebook.appevents.AppEventsConstants
import com.facebook.appevents.AppEventsLogger
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.math.BigDecimal
import java.util.Currency

class MainActivity : FlutterActivity() {
    companion object {
        private const val APP_CHANNEL = "com.crushcall.partner/app"
        private const val SOUND_CHANNEL = "com.crushcall.partner/sound"
        private const val FACEBOOK_CHANNEL = "com.crushcall.partner/facebook"
        private const val FACEBOOK_TAG = "FacebookInit"
        private const val APP_TAG = "PartnerAppChannel"
        private const val NOTIFICATION_DEBOUNCE_MS = 500L
        private val lock = Any()
        @Volatile private var fbInitialized = false
    }

    private var fbLogger: AppEventsLogger? = null
    private var ringtonePlayer: MediaPlayer? = null
    private var notificationPlayer: MediaPlayer? = null
    private var lastNotificationAtMs: Long = 0L

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, APP_CHANNEL)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "getAppVersion" -> result.success(getAppVersionInfo())
                    "openUrl" -> {
                        val url = call.argument<String>("url")?.trim().orEmpty()
                        result.success(openExternalUrl(url))
                    }
                    else -> result.notImplemented()
                }
            }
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
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, FACEBOOK_CHANNEL)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "initialize" -> {
                        val appId = call.argument<String>("appId")?.trim().orEmpty()
                        val token = call.argument<String>("clientToken")?.trim().orEmpty()
                        if (appId.isEmpty() || token.isEmpty()) {
                            result.success(false)
                        } else {
                            result.success(initFacebook(appId, token))
                        }
                    }
                    "logEvent" -> result.success(
                        logFacebookEvent(
                            call.argument("name"),
                            call.argument("standard"),
                            call.argument("valueToSum"),
                            call.argument("params"),
                        )
                    )
                    "logPurchase" -> result.success(
                        logFacebookPurchase(
                            call.argument("amount"),
                            call.argument("currency"),
                            call.argument("params"),
                        )
                    )
                    else -> result.notImplemented()
                }
            }
    }

    private fun getAppVersionInfo(): Map<String, Any>? {
        return try {
            val info = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                packageManager.getPackageInfo(
                    packageName,
                    android.content.pm.PackageManager.PackageInfoFlags.of(0),
                )
            } else {
                @Suppress("DEPRECATION")
                packageManager.getPackageInfo(packageName, 0)
            }
            val code = PackageInfoCompat.getLongVersionCode(info).toInt()
            mapOf(
                "versionName" to (info.versionName ?: ""),
                "buildNumber" to code,
            )
        } catch (e: Exception) {
            Log.e(APP_TAG, "getAppVersion failed", e)
            null
        }
    }

    private fun openExternalUrl(url: String): Boolean {
        if (url.isEmpty()) return false
        return try {
            val intent = Intent(Intent.ACTION_VIEW, Uri.parse(url)).apply {
                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            }
            startActivity(intent)
            true
        } catch (e: Exception) {
            Log.e(APP_TAG, "openExternalUrl failed for $url", e)
            false
        }
    }

    private fun initFacebook(appId: String, token: String): Boolean {
        synchronized(lock) {
            if (fbInitialized) return true
            return try {
                FacebookSdk.setApplicationId(appId)
                FacebookSdk.setClientToken(token)
                FacebookSdk.setAutoInitEnabled(true)
                FacebookSdk.setAutoLogAppEventsEnabled(true)
                FacebookSdk.fullyInitialize()
                fbInitialized = true
                Log.i(FACEBOOK_TAG, "Facebook SDK initialized (appId=$appId)")
                true
            } catch (e: Exception) {
                Log.e(FACEBOOK_TAG, "Facebook SDK init failed", e)
                false
            }
        }
    }

    private fun facebookLogger(): AppEventsLogger? {
        if (!fbInitialized) return null
        return fbLogger ?: AppEventsLogger.newLogger(applicationContext).also { fbLogger = it }
    }

    /** Meta Standard Events, by short key -> the SDK's own constant. */
    private fun standardFacebookEventName(key: String?): String? = when (key) {
        "completed_registration" -> AppEventsConstants.EVENT_NAME_COMPLETED_REGISTRATION
        "initiated_checkout" -> AppEventsConstants.EVENT_NAME_INITIATED_CHECKOUT
        "viewed_content" -> AppEventsConstants.EVENT_NAME_VIEWED_CONTENT
        "searched" -> AppEventsConstants.EVENT_NAME_SEARCHED
        "added_to_wishlist" -> AppEventsConstants.EVENT_NAME_ADDED_TO_WISHLIST
        else -> null
    }

    private fun toFacebookBundle(map: Map<String, Any?>?): android.os.Bundle {
        val b = android.os.Bundle()
        map?.forEach { (k, v) ->
            when (v) {
                is String -> b.putString(k, v)
                is Int -> b.putInt(k, v)
                is Long -> b.putLong(k, v)
                is Double -> b.putDouble(k, v)
                is Boolean -> b.putInt(k, if (v) 1 else 0)
                else -> {}
            }
        }
        return b
    }

    private fun logFacebookEvent(
        name: String?,
        standard: String?,
        valueToSum: Double?,
        params: Map<String, Any?>?,
    ): Boolean {
        val l = facebookLogger() ?: return false
        val eventName = standardFacebookEventName(standard) ?: name ?: return false
        return try {
            if (valueToSum != null) l.logEvent(eventName, valueToSum, toFacebookBundle(params))
            else l.logEvent(eventName, toFacebookBundle(params))
            true
        } catch (e: Exception) {
            Log.e(FACEBOOK_TAG, "logEvent $eventName failed", e)
            false
        }
    }

    private fun logFacebookPurchase(
        amount: Double?,
        currency: String?,
        params: Map<String, Any?>?,
    ): Boolean {
        val l = facebookLogger() ?: return false
        if (amount == null || currency.isNullOrEmpty()) return false
        return try {
            l.logPurchase(
                BigDecimal.valueOf(amount),
                Currency.getInstance(currency),
                toFacebookBundle(params),
            )
            true
        } catch (e: Exception) {
            Log.e(FACEBOOK_TAG, "logPurchase failed", e)
            false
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
