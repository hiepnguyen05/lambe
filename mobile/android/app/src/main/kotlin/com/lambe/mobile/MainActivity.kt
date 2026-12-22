package com.lambe.mobile

import android.app.NotificationChannel
import android.app.NotificationManager
import android.content.Context
import android.content.ContentValues
import android.content.Intent
import android.media.AudioAttributes
import android.media.AudioManager
import android.media.RingtoneManager
import android.os.Handler
import android.os.Looper
import android.os.Build
import android.os.Environment
import android.provider.MediaStore
import android.provider.Settings
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.io.FileOutputStream

class MainActivity : FlutterActivity() {
    override fun provideFlutterEngine(context: Context): FlutterEngine? =
        ProviderEngineRetention.retained

    override fun shouldDestroyEngineWithHost(): Boolean =
        flutterEngine == null || ProviderEngineRetention.retained !== flutterEngine

    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "com.lambe.mobile/media_store")
            .setMethodCallHandler(null)
        ProviderEngineRetention.detach(flutterEngine)
        super.cleanUpFlutterEngine(flutterEngine)
    }

    private fun createOrderNotificationChannel() {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return
        val channel = NotificationChannel(
            "lambe_provider_new_orders_v1", "Đơn hàng mới cho đối tác",
            NotificationManager.IMPORTANCE_HIGH,
        ).apply {
            description = "Thông báo đơn mới, rung nhiều nhịp để đối tác kịp phản hồi."
            enableVibration(true)
            vibrationPattern = longArrayOf(0, 700, 250, 700, 250, 700, 250, 1000)
            setSound(RingtoneManager.getDefaultUri(RingtoneManager.TYPE_NOTIFICATION),
                AudioAttributes.Builder().setUsage(AudioAttributes.USAGE_NOTIFICATION).build())
        }
        getSystemService(NotificationManager::class.java).createNotificationChannel(channel)
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        ProviderEngineRetention.attach(flutterEngine, applicationContext)
        createOrderNotificationChannel()
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "com.lambe.mobile/media_store",
        ).setMethodCallHandler { call, result ->
            if (call.method == "saveImageToGallery") {
                val bytes = call.argument<ByteArray>("bytes")
                val fileName = call.argument<String>("fileName") ?: "vietqr_lambe.png"
                if (bytes == null || bytes.isEmpty()) {
                    result.error("INVALID_ARGS", "Missing image bytes", null)
                    return@setMethodCallHandler
                }
                try {
                    val saved = savePngToGallery(bytes, fileName)
                    result.success(saved)
                } catch (e: Exception) {
                    result.error("SAVE_FAILED", e.message, null)
                }
            } else {
                result.notImplemented()
            }
        }
    }

    private fun savePngToGallery(bytes: ByteArray, fileName: String): Boolean {
        val resolver = applicationContext.contentResolver
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            val values = ContentValues().apply {
                put(MediaStore.Images.Media.DISPLAY_NAME, fileName)
                put(MediaStore.Images.Media.MIME_TYPE, "image/png")
                put(
                    MediaStore.Images.Media.RELATIVE_PATH,
                    "${Environment.DIRECTORY_PICTURES}/Lambe",
                )
                put(MediaStore.Images.Media.IS_PENDING, 1)
            }
            val uri = resolver.insert(MediaStore.Images.Media.EXTERNAL_CONTENT_URI, values)
                ?: return false
            resolver.openOutputStream(uri)?.use { stream ->
                stream.write(bytes)
                stream.flush()
            } ?: return false
            values.clear()
            values.put(MediaStore.Images.Media.IS_PENDING, 0)
            resolver.update(uri, values, null, null)
            return true
        } else {
            val dir = File(
                Environment.getExternalStoragePublicDirectory(Environment.DIRECTORY_PICTURES),
                "Lambe",
            )
            if (!dir.exists()) dir.mkdirs()
            val file = File(dir, fileName)
            FileOutputStream(file).use { stream ->
                stream.write(bytes)
                stream.flush()
            }
            return true
        }
    }
}

/** The existing geolocator foreground service owns the sensor. Keep just its
 * Dart engine/session alive when the Activity task is dismissed. No disk tokens,
 * second engine, hidden location service, or restart after an OS force-stop. */
private object ProviderEngineRetention {
    var retained: FlutterEngine? = null
        private set
    private var attached: FlutterEngine? = null
    private var serviceOwner: FlutterEngine? = null
    private val mainHandler = Handler(Looper.getMainLooper())

    private fun locationService(context: Context) = Intent().setClassName(
        context, "com.baseflow.geolocator.GeolocatorLocationService",
    )

    fun attach(engine: FlutterEngine, context: Context) {
        attached = engine
        MethodChannel(engine.dartExecutor.binaryMessenger, "com.lambe.mobile/provider_location")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                "prepareEngine" -> {
                    // Geolocator normally only binds its service. Give it a started
                    // lifetime while the Activity is still visible; the same plugin
                    // promotes it to a location foreground service on subscription.
                    if (attached !== engine && retained !== engine) {
                        result.success(false)
                    } else {
                        try {
                            if (serviceOwner !== engine) {
                                if (context.startService(locationService(context)) == null) {
                                    result.success(false)
                                    return@setMethodCallHandler
                                }
                                serviceOwner = engine
                            }
                            retained = engine
                            result.success(true)
                        } catch (error: RuntimeException) {
                            result.error("LOCATION_SERVICE_START", error.message, null)
                        }
                    }
                }
                "retainEngine" -> {
                    val keep = call.arguments as? Boolean == true
                    if (keep && (attached === engine || retained === engine)) {
                        retained = engine
                    } else if (!keep) {
                        if (serviceOwner === engine) {
                            serviceOwner = null
                            context.stopService(locationService(context))
                        }
                        if (retained === engine) {
                            retained = null
                            if (attached !== engine) {
                            // Let the Dart stream cancellation and channel reply finish.
                                mainHandler.postDelayed({
                                    if (attached !== engine && retained !== engine) engine.destroy()
                                }, 1000)
                            }
                        }
                    }
                    result.success(null)
                }
                "orderAlertIssue" -> result.success(orderAlertIssue(context))
                "openOrderAlertSettings" -> {
                    val issue = call.arguments as? String
                    val intent = if (issue == "ringer_silent" || issue == "disturb_mode") {
                        Intent(Settings.ACTION_SOUND_SETTINGS)
                    } else if (issue == "notifications_disabled" && Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                        Intent(Settings.ACTION_APP_NOTIFICATION_SETTINGS)
                            .putExtra(Settings.EXTRA_APP_PACKAGE, context.packageName)
                    } else if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                        Intent(Settings.ACTION_CHANNEL_NOTIFICATION_SETTINGS)
                            .putExtra(Settings.EXTRA_APP_PACKAGE, context.packageName)
                            .putExtra(Settings.EXTRA_CHANNEL_ID, "lambe_provider_new_orders_v1")
                    } else Intent(Settings.ACTION_SOUND_SETTINGS)
                    try {
                        context.startActivity(intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
                        result.success(null)
                    } catch (error: RuntimeException) {
                        result.error("ALERT_SETTINGS", error.message, null)
                    }
                }
                else -> result.notImplemented()
                }
            }
    }

    private fun orderAlertIssue(context: Context): String? {
        val notifications = context.getSystemService(NotificationManager::class.java)
        val audio = context.getSystemService(AudioManager::class.java)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.N &&
            !notifications.areNotificationsEnabled()) return "notifications_disabled"
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val channel = notifications.getNotificationChannel("lambe_provider_new_orders_v1")
            if (channel == null || channel.importance < NotificationManager.IMPORTANCE_HIGH ||
                channel.sound == null || !channel.shouldVibrate()) return "channel_silent"
        }
        if (audio.ringerMode != AudioManager.RINGER_MODE_NORMAL ||
            audio.getStreamVolume(AudioManager.STREAM_NOTIFICATION) == 0) return "ringer_silent"
        if (notifications.currentInterruptionFilter != NotificationManager.INTERRUPTION_FILTER_ALL &&
            notifications.currentInterruptionFilter != NotificationManager.INTERRUPTION_FILTER_UNKNOWN) return "disturb_mode"
        return null
    }

    fun detach(engine: FlutterEngine) {
        if (attached === engine) attached = null
        if (retained !== engine) {
            MethodChannel(engine.dartExecutor.binaryMessenger, "com.lambe.mobile/provider_location")
                .setMethodCallHandler(null)
        }
    }
}
