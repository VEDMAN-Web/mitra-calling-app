package com.crushcall.realvideo.com

import android.os.Bundle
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

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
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

    companion object {
        private const val CHANNEL = "com.crushcall.realvideo/facebook"
        private const val TAG = "FacebookInit"
        private val lock = Any()
        @Volatile private var initialized = false
    }
}
