package ae.heej.hongik_ingan

import android.Manifest
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Build
import android.view.WindowManager
import androidx.core.app.ActivityCompat
import androidx.core.content.ContextCompat
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private var highBrightness = false
    private var pendingNotificationPermissionResult: MethodChannel.Result? = null
    private var seatReminderChannel: MethodChannel? = null
    private var openMySeatPending = false

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "hongik_ingan/screen")
            .setMethodCallHandler { call, result ->
                if (call.method != "setHighBrightness") {
                    result.notImplemented()
                    return@setMethodCallHandler
                }
                applyHighBrightness(call.arguments == true)
                result.success(null)
            }

        consumeOpenMySeatIntent(intent)
        val reminderChannel =
            MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "hongik_ingan/seat_reminder")
        seatReminderChannel = reminderChannel
        reminderChannel
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "hasNotificationPermission" -> {
                        result.success(hasNotificationPermission())
                    }

                    "requestNotificationPermission" -> {
                        if (hasNotificationPermission()) {
                            result.success(true)
                            return@setMethodCallHandler
                        }
                        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.TIRAMISU) {
                            result.success(true)
                            return@setMethodCallHandler
                        }
                        pendingNotificationPermissionResult?.success(false)
                        pendingNotificationPermissionResult = result
                        ActivityCompat.requestPermissions(
                            this,
                            arrayOf(Manifest.permission.POST_NOTIFICATIONS),
                            NOTIFICATION_PERMISSION_REQUEST_CODE,
                        )
                    }

                    "scheduleReminder" -> {
                        val triggerAtMillis = call.argument<Number>("triggerAtMillis")?.toLong()
                        val checkOutTimeText = call.argument<String>("checkOutTimeText")
                        val roomName = call.argument<String>("roomName")
                        val seatNumber = call.argument<String>("seatNumber")
                        val serverUrl = call.argument<String>("serverUrl")
                        val roomNo = call.argument<String>("roomNo")
                        val assignmentKey = call.argument<String>("assignmentKey")

                        if (
                            triggerAtMillis == null ||
                            checkOutTimeText.isNullOrBlank() ||
                            roomName.isNullOrBlank() ||
                            seatNumber.isNullOrBlank() ||
                            assignmentKey.isNullOrBlank()
                        ) {
                            result.success(false)
                            return@setMethodCallHandler
                        }

                        val scheduled = SeatExpiryReminderManager.schedule(
                            context = this,
                            triggerAtMillis = triggerAtMillis,
                            checkOutTimeText = checkOutTimeText,
                            roomName = roomName,
                            seatNumber = seatNumber,
                            serverUrl = serverUrl,
                            roomNo = roomNo,
                            assignmentKey = assignmentKey,
                        )
                        result.success(scheduled)
                    }

                    "cancelReminder" -> {
                        SeatExpiryReminderManager.cancel(this)
                        result.success(null)
                    }

                    "consumePendingOpenMySeat" -> {
                        val pending = openMySeatPending
                        openMySeatPending = false
                        result.success(pending)
                    }

                    else -> result.notImplemented()
                }
            }
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray,
    ) {
        if (requestCode == NOTIFICATION_PERMISSION_REQUEST_CODE) {
            val granted = grantResults.isNotEmpty() &&
                grantResults[0] == PackageManager.PERMISSION_GRANTED
            pendingNotificationPermissionResult?.success(granted)
            pendingNotificationPermissionResult = null
            return
        }
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        if (consumeOpenMySeatIntent(intent)) {
            seatReminderChannel?.let { channel ->
                openMySeatPending = false
                channel.invokeMethod("openMySeat", null)
            }
        }
    }

    private fun consumeOpenMySeatIntent(intent: Intent?): Boolean {
        if (intent?.getBooleanExtra(EXTRA_OPEN_MY_SEAT, false) != true) {
            return false
        }
        intent.removeExtra(EXTRA_OPEN_MY_SEAT)
        openMySeatPending = true
        return true
    }

    override fun onPause() {
        if (highBrightness) {
            applyHighBrightness(false)
        }
        super.onPause()
    }

    private fun hasNotificationPermission(): Boolean {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.TIRAMISU) {
            return true
        }
        return ContextCompat.checkSelfPermission(
            this,
            Manifest.permission.POST_NOTIFICATIONS,
        ) == PackageManager.PERMISSION_GRANTED
    }

    private fun applyHighBrightness(enabled: Boolean) {
        highBrightness = enabled
        window.attributes = window.attributes.apply {
            screenBrightness = if (enabled) {
                WindowManager.LayoutParams.BRIGHTNESS_OVERRIDE_FULL
            } else {
                WindowManager.LayoutParams.BRIGHTNESS_OVERRIDE_NONE
            }
        }
    }

    companion object {
        private const val NOTIFICATION_PERMISSION_REQUEST_CODE = 4102
    }
}
