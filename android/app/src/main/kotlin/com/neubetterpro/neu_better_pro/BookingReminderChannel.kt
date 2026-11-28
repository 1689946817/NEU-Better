package com.neubetterpro.neu_better_pro

import android.app.AlarmManager
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.provider.Settings
import androidx.core.app.NotificationCompat
import androidx.core.app.NotificationManagerCompat
import io.flutter.embedding.android.FlutterActivity
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel

/** Local notification only. No credentials, personnel, booking work or network access. */
class BookingReminderChannel(private val activity: FlutterActivity, messenger: BinaryMessenger) {
    private val channel = MethodChannel(messenger, "neu_better/booking_reminders")
    private var pending: String? = null

    init {
        acceptIntent(activity.intent, false)
        channel.setMethodCallHandler { call, result ->
            try {
                when (call.method) {
                    "status" -> result.success(BookingReminderReceiver.status(activity))
                    "activate" -> {
                        val account = call.arguments as? String ?: ""
                        require(account.isEmpty() || BookingReminderPolicy.validAccount(account))
                        BookingReminderReceiver.activate(activity, account)
                        result.success(BookingReminderReceiver.status(activity))
                    }
                    "schedule" -> {
                        val account = call.argument<String>("account") ?: ""
                        val at = call.argument<Number>("at")?.toLong() ?: 0L
                        BookingReminderReceiver.schedule(activity, account, at)
                        result.success(BookingReminderReceiver.status(activity))
                    }
                    "cancel" -> {
                        BookingReminderReceiver.cancel(activity, true)
                        result.success(null)
                    }
                    "consume" -> { val value = pending; pending = null; result.success(value) }
                    "notificationSettings" -> {
                        activity.startActivity(if (Build.VERSION.SDK_INT >= 26) Intent(Settings.ACTION_APP_NOTIFICATION_SETTINGS)
                            .putExtra(Settings.EXTRA_APP_PACKAGE, activity.packageName) else Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, Uri.parse("package:${activity.packageName}")))
                        result.success(null)
                    }
                    "exactSettings" -> {
                        if (Build.VERSION.SDK_INT >= 31) activity.startActivity(Intent(
                            Settings.ACTION_REQUEST_SCHEDULE_EXACT_ALARM,
                            Uri.parse("package:${activity.packageName}")))
                        result.success(null)
                    }
                    else -> result.notImplemented()
                }
            } catch (_: Exception) { result.error("reminder_failed", "Unable to update local reminder", null) }
        }
    }

    fun acceptIntent(intent: Intent?, notify: Boolean = true) {
        val account = intent?.getStringExtra(EXTRA) ?: return
        intent.removeExtra(EXTRA)
        if (!BookingReminderPolicy.validAccount(account)) return
        pending = account
        if (notify) channel.invokeMethod("openReminder", account)
    }
    companion object { const val EXTRA = "bookingReminderAccount" }
}

class BookingReminderReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        if (intent.action != FIRE) { restore(context); return }
        val prefs = prefs(context)
        val account = prefs.getString("account", "") ?: ""
        val at = prefs.getLong("at", 0)
        if (!BookingReminderPolicy.deliver(prefs.getString("active", ""), account,
                at, intent.getLongExtra("at", -1), System.currentTimeMillis())) return
        // Consume before posting: duplicate broadcasts cannot produce a notification burst.
        prefs.edit().remove("account").remove("at").putLong("deliveredAt", at).apply()
        if (!notifications(context)) return
        val launch = Intent(context, MainActivity::class.java)
            .addFlags(Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_CLEAR_TOP)
            .putExtra(BookingReminderChannel.EXTRA, account)
        val click = PendingIntent.getActivity(context, ID, launch,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
        val notification = NotificationCompat.Builder(context, CHANNEL)
            .setSmallIcon(context.applicationInfo.icon)
            .setContentTitle("预约准备提醒")
            .setContentText("已到预约准备提醒时间，点击打开应用查看计划。")
            .setVisibility(NotificationCompat.VISIBILITY_PRIVATE)
            .setContentIntent(click).setAutoCancel(true).build()
        try { NotificationManagerCompat.from(context).notify(ID, notification) }
        catch (_: SecurityException) { /* Permission can change between status and notify. */ }
    }

    companion object {
        private const val CHANNEL = "booking_preparation_v1"
        private const val ID = 4817
        private const val FIRE = "com.neubetterpro.neu_better_pro.BOOKING_REMINDER"
        private fun prefs(c: Context) = c.getSharedPreferences("booking_reminder_minimal", Context.MODE_PRIVATE)
        private fun alarms(c: Context) = c.getSystemService(Context.ALARM_SERVICE) as AlarmManager
        private fun operation(c: Context, at: Long = 0) = PendingIntent.getBroadcast(c, ID,
            Intent(c, BookingReminderReceiver::class.java).setAction(FIRE).setData(Uri.parse("neu-reminder://alarm/$at")).putExtra("at", at),
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
        private fun ensureChannel(c: Context) {
            if (Build.VERSION.SDK_INT >= 26) {
                val manager = c.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
                manager.createNotificationChannel(NotificationChannel(CHANNEL, "预约准备提醒", NotificationManager.IMPORTANCE_DEFAULT))
            }
        }
        private fun notifications(c: Context): Boolean {
            ensureChannel(c)
            if (!NotificationManagerCompat.from(c).areNotificationsEnabled()) return false
            if (Build.VERSION.SDK_INT >= 26) {
                val manager = c.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
                if (manager.getNotificationChannel(CHANNEL)?.importance == NotificationManager.IMPORTANCE_NONE) return false
            }
            return true
        }
        fun status(c: Context): Map<String, Any> {
            val p = prefs(c)
            return mapOf("notifications" to notifications(c),
                "exact" to (Build.VERSION.SDK_INT < 31 || alarms(c).canScheduleExactAlarms()),
                "scheduledAt" to p.getLong("at", 0), "deliveredAt" to p.getLong("deliveredAt", 0))
        }
        fun activate(c: Context, account: String) {
            val p = prefs(c)
            if (p.getString("active", "") != account) {
                cancel(c, true)
                p.edit().putString("active", account).apply()
            }
            restore(c)
        }
        fun cancel(c: Context, clear: Boolean) {
            alarms(c).cancel(operation(c, prefs(c).getLong("at", 0)))
            NotificationManagerCompat.from(c).cancel(ID)
            if (clear) prefs(c).edit().remove("account").remove("at").remove("deliveredAt").apply()
        }
        fun schedule(c: Context, account: String, at: Long) {
            require(BookingReminderPolicy.restore(prefs(c).getString("active", ""), account, at, System.currentTimeMillis()))
            val p = prefs(c)
            val previous = p.getLong("at", 0)
            install(c, at)
            if (!p.edit().putString("account", account).putLong("at", at).remove("deliveredAt").commit()) {
                if (previous != at) alarms(c).cancel(operation(c, at))
                throw IllegalStateException("Unable to persist reminder")
            }
            if (previous > 0 && previous != at) alarms(c).cancel(operation(c, previous))
            NotificationManagerCompat.from(c).cancel(ID)
        }
        private fun install(c: Context, at: Long) {
            val manager = alarms(c)
            val operation = operation(c, at)
            try {
                if (Build.VERSION.SDK_INT < 31 || manager.canScheduleExactAlarms()) {
                    manager.setExactAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, at, operation)
                    return
                }
            } catch (_: SecurityException) { /* Revocation race: use the explicitly reported fallback. */ }
            manager.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, at, operation)
        }
        fun restore(c: Context) {
            val p = prefs(c)
            val account = p.getString("account", "") ?: ""
            val at = p.getLong("at", 0)
            if (BookingReminderPolicy.restore(p.getString("active", ""), account, at, System.currentTimeMillis())) {
                install(c, at)
            } else if (at > 0) {
                cancel(c, true)
            }
        }
    }
}
