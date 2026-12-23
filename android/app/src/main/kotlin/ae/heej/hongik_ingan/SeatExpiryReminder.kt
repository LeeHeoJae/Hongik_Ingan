package ae.heej.hongik_ingan

import android.Manifest
import android.app.AlarmManager
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Build
import android.util.Log
import androidx.core.app.NotificationCompat
import androidx.core.app.NotificationManagerCompat
import androidx.core.content.ContextCompat
import java.io.BufferedReader
import java.io.InputStreamReader
import java.io.OutputStreamWriter
import java.net.HttpURLConnection
import java.net.URL
import java.net.URLEncoder
import java.nio.charset.Charset
import java.util.regex.Pattern

private const val PREFS_NAME = "seat_expiry_reminder_prefs"
private const val LOG_TAG = "SeatExpiryReminder"
private const val PREF_ACTIVE_KEY = "active_key"
private const val PREF_TRIGGER_AT = "trigger_at"
private const val CHANNEL_ID = "seat_expiry_reminder"
private const val CHANNEL_NAME = "열람실 좌석 만료 알림"
private const val NOTIFICATION_ID = 4101
private const val ALARM_REQUEST_CODE = 4101
private const val CONTENT_REQUEST_CODE = 4103

private const val EXTRA_ASSIGNMENT_KEY = "assignment_key"
internal const val EXTRA_OPEN_MY_SEAT = "open_my_seat"
private const val EXTRA_CHECK_OUT_TEXT = "check_out_text"
private const val EXTRA_ROOM_NAME = "room_name"
private const val EXTRA_SEAT_NUMBER = "seat_number"
private const val EXTRA_SERVER_URL = "server_url"
private const val EXTRA_ROOM_NO = "room_no"

object SeatExpiryReminderManager {
    fun ensureChannel(context: Context) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return
        val manager =
            context.getSystemService(Context.NOTIFICATION_SERVICE) as? NotificationManager
                ?: return
        if (manager.getNotificationChannel(CHANNEL_ID) != null) return
        val channel = NotificationChannel(
            CHANNEL_ID,
            CHANNEL_NAME,
            NotificationManager.IMPORTANCE_HIGH,
        ).apply {
            description = "열람실 좌석 만료 30분 전에 좌석 점유 여부를 확인해 알려드려요."
        }
        manager.createNotificationChannel(channel)
    }

    fun schedule(
        context: Context,
        triggerAtMillis: Long,
        checkOutTimeText: String,
        roomName: String,
        seatNumber: String,
        serverUrl: String?,
        roomNo: String?,
        assignmentKey: String,
    ): Boolean {
        cancel(context)
        if (triggerAtMillis <= System.currentTimeMillis()) {
            return false
        }

        ensureChannel(context)
        context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
            .edit()
            .putString(PREF_ACTIVE_KEY, assignmentKey)
            .putLong(PREF_TRIGGER_AT, triggerAtMillis)
            .putString(EXTRA_CHECK_OUT_TEXT, checkOutTimeText)
            .putString(EXTRA_ROOM_NAME, roomName)
            .putString(EXTRA_SEAT_NUMBER, seatNumber)
            .putString(EXTRA_SERVER_URL, serverUrl)
            .putString(EXTRA_ROOM_NO, roomNo)
            .apply()
        return setAlarm(context)
    }

    /** 재부팅하면 사라지는 알람을 저장해 둔 내용으로 다시 등록한다. */
    fun restoreAfterBoot(context: Context) {
        val triggerAtMillis = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
            .getLong(PREF_TRIGGER_AT, 0)
        if (triggerAtMillis <= System.currentTimeMillis()) {
            cancel(context)
            return
        }
        setAlarm(context)
    }

    private fun setAlarm(context: Context): Boolean {
        val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
        val triggerAtMillis = prefs.getLong(PREF_TRIGGER_AT, 0)
        val serverUrl = prefs.getString(EXTRA_SERVER_URL, null)
        val roomNo = prefs.getString(EXTRA_ROOM_NO, null)
        val intent = Intent(context, SeatExpiryReminderReceiver::class.java).apply {
            putExtra(EXTRA_ASSIGNMENT_KEY, prefs.getString(PREF_ACTIVE_KEY, null))
            putExtra(EXTRA_CHECK_OUT_TEXT, prefs.getString(EXTRA_CHECK_OUT_TEXT, null))
            putExtra(EXTRA_ROOM_NAME, prefs.getString(EXTRA_ROOM_NAME, null))
            putExtra(EXTRA_SEAT_NUMBER, prefs.getString(EXTRA_SEAT_NUMBER, null))
            putExtra(EXTRA_SERVER_URL, serverUrl ?: "")
            putExtra(EXTRA_ROOM_NO, roomNo ?: "")
        }

        val flags = PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        val pendingIntent = PendingIntent.getBroadcast(
            context,
            ALARM_REQUEST_CODE,
            intent,
            flags,
        )

        val alarmManager =
            context.getSystemService(Context.ALARM_SERVICE) as? AlarmManager ?: return false
        alarmManager.setAndAllowWhileIdle(
            AlarmManager.RTC_WAKEUP,
            triggerAtMillis,
            pendingIntent,
        )
        Log.d(LOG_TAG, "scheduled reminder triggerAtMillis=$triggerAtMillis hasRoom=${!serverUrl.isNullOrBlank() && !roomNo.isNullOrBlank()}")
        return true
    }

    fun cancel(context: Context) {
        val intent = Intent(context, SeatExpiryReminderReceiver::class.java)
        val flags = PendingIntent.FLAG_NO_CREATE or PendingIntent.FLAG_IMMUTABLE
        val existing = PendingIntent.getBroadcast(
            context,
            ALARM_REQUEST_CODE,
            intent,
            flags,
        )
        if (existing != null) {
            val alarmManager = context.getSystemService(Context.ALARM_SERVICE) as? AlarmManager
            alarmManager?.cancel(existing)
            existing.cancel()
        }
        context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
            .edit()
            .clear()
            .apply()
        NotificationManagerCompat.from(context).cancel(NOTIFICATION_ID)
        Log.d(LOG_TAG, "canceled reminder")
    }

    internal fun activeKey(context: Context): String? {
        return context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
            .getString(PREF_ACTIVE_KEY, null)
    }

    internal fun clearActiveKeyIfMatches(context: Context, assignmentKey: String) {
        val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
        if (prefs.getString(PREF_ACTIVE_KEY, null) == assignmentKey) {
            prefs.edit().clear().apply()
        }
    }

    internal fun channelId(): String = CHANNEL_ID
    internal fun notificationId(): Int = NOTIFICATION_ID
}

class SeatExpiryReminderBootReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        if (intent.action == Intent.ACTION_BOOT_COMPLETED) {
            SeatExpiryReminderManager.restoreAfterBoot(context)
        }
    }
}

private enum class NativeSeatOccupancy { OCCUPIED, EMPTY, UNKNOWN }

class SeatExpiryReminderReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        val assignmentKey = intent.getStringExtra(EXTRA_ASSIGNMENT_KEY) ?: return
        if (SeatExpiryReminderManager.activeKey(context) != assignmentKey) {
            return
        }

        val checkOutText = intent.getStringExtra(EXTRA_CHECK_OUT_TEXT).orEmpty()
        val roomName = intent.getStringExtra(EXTRA_ROOM_NAME).orEmpty()
        val seatNumber = intent.getStringExtra(EXTRA_SEAT_NUMBER).orEmpty()
        val serverUrl = intent.getStringExtra(EXTRA_SERVER_URL).orEmpty()
        val roomNo = intent.getStringExtra(EXTRA_ROOM_NO).orEmpty()

        val appContext = context.applicationContext
        val pendingResult = goAsync()
        Thread {
            try {
                val occupancy = if (
                    serverUrl.isNotBlank() &&
                    roomNo.isNotBlank() &&
                    seatNumber.isNotBlank()
                ) {
                    checkSeatOccupancy(serverUrl, roomNo, seatNumber)
                } else {
                    NativeSeatOccupancy.UNKNOWN
                }

                if (SeatExpiryReminderManager.activeKey(appContext) != assignmentKey) {
                    return@Thread
                }

                if (occupancy == NativeSeatOccupancy.EMPTY) {
                    Log.d(LOG_TAG, "suppressed notification occupancy=EMPTY")
                    SeatExpiryReminderManager.clearActiveKeyIfMatches(appContext, assignmentKey)
                    return@Thread
                }

                val shortBody = "$roomName ${seatNumber}번 · ${checkOutText}까지"
                val bigBody = if (occupancy == NativeSeatOccupancy.OCCUPIED) {
                    "$roomName ${seatNumber}번 · ${checkOutText}까지 이용할 수 있어요. 필요하면 연장해 주세요."
                } else {
                    "$roomName ${seatNumber}번 · ${checkOutText}까지예요. 이미 반납하셨다면 무시해 주세요."
                }

                Log.d(LOG_TAG, "posting notification occupancy=$occupancy")
                postNotification(appContext, shortBody, bigBody)
                SeatExpiryReminderManager.clearActiveKeyIfMatches(appContext, assignmentKey)
            } finally {
                pendingResult.finish()
            }
        }.start()
    }

    private fun postNotification(
        context: Context,
        contentText: String,
        bigText: String,
    ) {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            val granted = ContextCompat.checkSelfPermission(
                context,
                Manifest.permission.POST_NOTIFICATIONS,
            ) == PackageManager.PERMISSION_GRANTED
            if (!granted) return
        }

        SeatExpiryReminderManager.ensureChannel(context)
        val launchIntent = Intent(context, MainActivity::class.java).apply {
            flags = Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_CLEAR_TOP
            putExtra(EXTRA_OPEN_MY_SEAT, true)
        }
        val contentIntent = PendingIntent.getActivity(
            context,
            CONTENT_REQUEST_CODE,
            launchIntent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )

        val notification = NotificationCompat.Builder(context, SeatExpiryReminderManager.channelId())
            .setSmallIcon(R.drawable.ic_notification_seat)
            .setColor(0xFF05014A.toInt())
            .setContentTitle("좌석 만료 30분 전")
            .setContentText(contentText)
            .setStyle(NotificationCompat.BigTextStyle().bigText(bigText))
            .setPriority(NotificationCompat.PRIORITY_HIGH)
            .setAutoCancel(true)
            .setContentIntent(contentIntent)
            .build()

        NotificationManagerCompat.from(context).notify(
            SeatExpiryReminderManager.notificationId(),
            notification,
        )
    }

    private fun checkSeatOccupancy(
        serverUrl: String,
        roomNo: String,
        seatNumber: String,
    ): NativeSeatOccupancy {
        return try {
            val getHtml = fetchUrl(serverUrl, null) ?: return NativeSeatOccupancy.UNKNOWN
            val selectedRoom = findHiddenInput(getHtml, "Roon_no")
            val seatMapHtml = if (selectedRoom == roomNo) {
                getHtml
            } else {
                val viewState = findHiddenInput(getHtml, "__VIEWSTATE")
                    ?: return NativeSeatOccupancy.UNKNOWN
                val viewStateGen = findHiddenInput(getHtml, "__VIEWSTATEGENERATOR")
                    ?: return NativeSeatOccupancy.UNKNOWN
                val eventValidation = findHiddenInput(getHtml, "__EVENTVALIDATION")
                    ?: return NativeSeatOccupancy.UNKNOWN
                val formBody = buildString {
                    append("__VIEWSTATE=").append(encode(viewState))
                    append("&__VIEWSTATEGENERATOR=").append(encode(viewStateGen))
                    append("&__EVENTVALIDATION=").append(encode(eventValidation))
                    append("&Roon_no=").append(encode(roomNo))
                }
                fetchUrl(serverUrl, formBody) ?: return NativeSeatOccupancy.UNKNOWN
            }
            parseSeatStatus(seatMapHtml, seatNumber)
        } catch (_: Exception) {
            NativeSeatOccupancy.UNKNOWN
        }
    }

    private fun fetchUrl(urlString: String, formBody: String?): String? {
        val connection = (URL(urlString).openConnection() as HttpURLConnection).apply {
            connectTimeout = 4500
            readTimeout = 4500
            instanceFollowRedirects = true
            setRequestProperty("Accept", "text/html,*/*")
            if (formBody != null) {
                requestMethod = "POST"
                doOutput = true
                setRequestProperty("Content-Type", "application/x-www-form-urlencoded")
            } else {
                requestMethod = "GET"
            }
        }
        return try {
            if (formBody != null) {
                OutputStreamWriter(connection.outputStream, Charsets.UTF_8).use { writer ->
                    writer.write(formBody)
                    writer.flush()
                }
            }
            if (connection.responseCode != HttpURLConnection.HTTP_OK) return null
            val charset = try {
                Charset.forName("MS949")
            } catch (_: Exception) {
                Charset.forName("EUC-KR")
            }
            BufferedReader(InputStreamReader(connection.inputStream, charset)).use { it.readText() }
        } finally {
            connection.disconnect()
        }
    }

    private fun encode(value: String): String = URLEncoder.encode(value, "UTF-8")

    private fun findHiddenInput(html: String, id: String): String? {
        val escapedId = Pattern.quote(id)
        val forward = Pattern.compile(
            """id=["']$escapedId["'][^>]*value=["']([^"']*)["']""",
            Pattern.CASE_INSENSITIVE,
        )
        val forwardMatch = forward.matcher(html)
        if (forwardMatch.find()) return forwardMatch.group(1)
        val reverse = Pattern.compile(
            """value=["']([^"']*)["'][^>]*id=["']$escapedId["']""",
            Pattern.CASE_INSENSITIVE,
        )
        val reverseMatch = reverse.matcher(html)
        if (reverseMatch.find()) return reverseMatch.group(1)
        return null
    }

    private fun parseSeatStatus(html: String, targetSeat: String): NativeSeatOccupancy {
        val tdPattern = Pattern.compile(
            """<td[^>]*class=["']([^"']+)["'][^>]*>\s*${Pattern.quote(targetSeat)}\s*</td>""",
            Pattern.CASE_INSENSITIVE,
        )
        val matcher = tdPattern.matcher(html)
        while (matcher.find()) {
            val tokens = matcher.group(1)
                .orEmpty()
                .trim()
                .split(Regex("""\s+"""))
                .toSet()
            if ("Style10" in tokens || "Style_10" in tokens) {
                return NativeSeatOccupancy.OCCUPIED
            }
            if ("Style1" in tokens || "Style_1" in tokens || "Style9" in tokens || "Style_9" in tokens) {
                return NativeSeatOccupancy.EMPTY
            }
        }
        return NativeSeatOccupancy.UNKNOWN
    }
}
