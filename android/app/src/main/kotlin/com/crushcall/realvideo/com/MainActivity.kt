package com.crushcall.realvideo.com

import android.app.NotificationChannel
import android.app.NotificationManager
import android.content.ContentResolver
import android.content.Context
import android.content.Intent
import android.media.AudioAttributes
import android.media.AudioFocusRequest
import android.media.AudioManager
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.provider.Settings
import android.util.Log
import com.facebook.FacebookSdk
import com.facebook.appevents.AppEventsConstants
import com.facebook.appevents.AppEventsLogger
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.math.BigDecimal
import java.util.Currency

class MainActivity : FlutterActivity() {
    private var logger: AppEventsLogger? = null
    private var audioFocusRequest: AudioFocusRequest? = null
    private val audioFocusChangeListener = AudioManager.OnAudioFocusChangeListener { }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        createMessageNotificationChannel()
    }

    private fun createMessageNotificationChannel() {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return
        try {
            val nm = getSystemService(Context.NOTIFICATION_SERVICE) as? NotificationManager ?: return
            val soundUri = Uri.parse(
                "${ContentResolver.SCHEME_ANDROID_RESOURCE}://$packageName/raw/message_tone"
            )
            val attrs = AudioAttributes.Builder()
                .setUsage(AudioAttributes.USAGE_NOTIFICATION)
                .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
                .build()
            val channel = NotificationChannel(
                MESSAGE_CHANNEL_ID,
                "Chat Messages",
                NotificationManager.IMPORTANCE_HIGH,
            ).apply {
                description = "New chat messages"
                enableVibration(true)
                enableLights(true)
                setSound(soundUri, attrs)
                setShowBadge(true)
            }
            nm.createNotificationChannel(channel)
        } catch (e: Exception) {
            Log.e(TAG, "createMessageNotificationChannel failed", e)
        }
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, APP_CHANNEL)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "openUrl" -> {
                        val url = call.argument<String>("url")?.trim().orEmpty()
                        result.success(openExternalUrl(url))
                    }
                    "getDeviceId" -> {
                        val id = try {
                            Settings.Secure.getString(
                                contentResolver,
                                Settings.Secure.ANDROID_ID,
                            )
                        } catch (_: Exception) {
                            null
                        }
                        result.success(id)
                    }
                    else -> result.notImplemented()
                }
            }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, AUDIO_CHANNEL)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "prepareMediaPlayback" -> {
                        val speakerOn = call.argument<Boolean>("speakerOn") ?: true
                        result.success(prepareMediaPlayback(speakerOn))
                    }
                    "releaseMediaPlayback" -> {
                        releaseMediaPlayback()
                        result.success(null)
                    }
                    else -> result.notImplemented()
                }
            }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL)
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
                    "logEvent" -> result.success(logEvent(call.argument("name"),
                        call.argument("standard"), call.argument("valueToSum"),
                        call.argument("params")))
                    "logPurchase" -> result.success(logPurchase(call.argument("amount"),
                        call.argument("currency"), call.argument("params")))
                    else -> result.notImplemented()
                }
            }
    }

    private fun initFacebook(appId: String, token: String): Boolean {
        synchronized(lock) {
            if (initialized) return true
            return try {
                FacebookSdk.setApplicationId(appId)
                FacebookSdk.setClientToken(token)
                FacebookSdk.setAutoInitEnabled(true)
                FacebookSdk.setAutoLogAppEventsEnabled(true)
                FacebookSdk.fullyInitialize()
                initialized = true
                Log.i(TAG, "Facebook SDK initialized (appId=$appId)")
                true
            } catch (e: Exception) {
                Log.e(TAG, "Facebook SDK init failed", e)
                false
            }
        }
    }

    private fun appLogger(): AppEventsLogger? {
        if (!initialized) return null
        return logger ?: AppEventsLogger.newLogger(applicationContext).also { logger = it }
    }

    /** Meta Standard Events, by short key -> the SDK's own constant. */
    private fun standardName(key: String?): String? = when (key) {
        "completed_registration" -> AppEventsConstants.EVENT_NAME_COMPLETED_REGISTRATION
        "initiated_checkout" -> AppEventsConstants.EVENT_NAME_INITIATED_CHECKOUT
        "viewed_content" -> AppEventsConstants.EVENT_NAME_VIEWED_CONTENT
        "searched" -> AppEventsConstants.EVENT_NAME_SEARCHED
        "added_to_wishlist" -> AppEventsConstants.EVENT_NAME_ADDED_TO_WISHLIST
        else -> null
    }

    private fun toBundle(map: Map<String, Any?>?): Bundle {
        val b = Bundle()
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

    private fun logEvent(
        name: String?, standard: String?, valueToSum: Double?, params: Map<String, Any?>?,
    ): Boolean {
        val l = appLogger() ?: return false
        val eventName = standardName(standard) ?: name ?: return false
        return try {
            if (valueToSum != null) l.logEvent(eventName, valueToSum, toBundle(params))
            else l.logEvent(eventName, toBundle(params))
            true
        } catch (e: Exception) {
            Log.e(TAG, "logEvent $eventName failed", e)
            false
        }
    }

    private fun logPurchase(amount: Double?, currency: String?, params: Map<String, Any?>?): Boolean {
        val l = appLogger() ?: return false
        if (amount == null || currency.isNullOrEmpty()) return false
        return try {
            l.logPurchase(BigDecimal.valueOf(amount), Currency.getInstance(currency), toBundle(params))
            true
        } catch (e: Exception) {
            Log.e(TAG, "logPurchase failed", e)
            false
        }
    }

    private fun prepareMediaPlayback(speakerOn: Boolean): Boolean {
        return try {
            val am = getSystemService(Context.AUDIO_SERVICE) as? AudioManager
                ?: return false
            // Reset any prior VoIP communication routing left by Agora so
            // media playback (ExoPlayer / video_player) plays on loudspeaker.
            if (am.isBluetoothScoOn) {
                @Suppress("DEPRECATION")
                am.stopBluetoothSco()
                @Suppress("DEPRECATION")
                am.isBluetoothScoOn = false
            }
            am.mode = AudioManager.MODE_NORMAL
            // In MODE_NORMAL, USAGE_MEDIA routes natively to loudspeaker (or
            // connected headset/A2DP); clear any stale VoIP speakerphone flag.
            @Suppress("DEPRECATION")
            am.isSpeakerphoneOn = false
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                val attrs = AudioAttributes.Builder()
                    .setUsage(AudioAttributes.USAGE_MEDIA)
                    .setContentType(AudioAttributes.CONTENT_TYPE_MOVIE)
                    .build()
                val req = AudioFocusRequest.Builder(AudioManager.AUDIOFOCUS_GAIN)
                    .setAudioAttributes(attrs)
                    .setOnAudioFocusChangeListener(audioFocusChangeListener)
                    .build()
                audioFocusRequest = req
                am.requestAudioFocus(req)
            } else {
                @Suppress("DEPRECATION")
                am.requestAudioFocus(
                    audioFocusChangeListener,
                    AudioManager.STREAM_MUSIC,
                    AudioManager.AUDIOFOCUS_GAIN,
                )
            }
            true
        } catch (e: Exception) {
            Log.e(AUDIO_TAG, "prepareMediaPlayback failed", e)
            false
        }
    }

    private fun releaseMediaPlayback() {
        try {
            val am = getSystemService(Context.AUDIO_SERVICE) as? AudioManager ?: return
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                audioFocusRequest?.let { am.abandonAudioFocusRequest(it) }
                audioFocusRequest = null
            } else {
                @Suppress("DEPRECATION")
                am.abandonAudioFocus(audioFocusChangeListener)
            }
        } catch (e: Exception) {
            Log.e(AUDIO_TAG, "releaseMediaPlayback failed", e)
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
            Log.e(TAG, "openExternalUrl failed for $url", e)
            false
        }
    }

    companion object {
        private const val MESSAGE_CHANNEL_ID = "partner_messages_v2"
        private const val APP_CHANNEL = "com.crushcall.realvideo/app"
        private const val AUDIO_CHANNEL = "com.crushcall.realvideo/audio"
        private const val AUDIO_TAG = "FakeCallAudio"
        private const val CHANNEL = "com.crushcall.realvideo/facebook"
        private const val TAG = "FacebookInit"
        private val lock = Any()
        @Volatile private var initialized = false
    }
}
