package com.neubetterpro.neu_better_pro

import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.provider.Settings
import androidx.core.app.NotificationCompat
import androidx.core.app.NotificationManagerCompat
import io.flutter.embedding.android.FlutterActivity
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel

/** Foreground queries only; stores no credentials or balances. */
class CampusCardAlertChannel(private val activity: FlutterActivity, messenger: BinaryMessenger) {
 private val channel=MethodChannel(messenger,"neu_better/campus_card_alerts")
 private var pending:String?=null
 private val prefs=activity.getSharedPreferences("campus_card_alert_route",0)
 init {
   acceptIntent(activity.intent,false)
   ensureChannel()
   channel.setMethodCallHandler { call,result ->
     try { when(call.method){
       "activate" -> {
         val owner = call.arguments as? String ?: ""
         require(owner.isEmpty() || valid(owner))
         if (prefs.getString("active", "") != owner) {
           NotificationManagerCompat.from(activity).cancel(ID)
           if (owner.isEmpty()) {
             pending = null
           }
         }
         prefs.edit().putString("active", owner).apply()
         result.success(null)
       }
       "status" -> result.success(enabled())
       "settings" -> {activity.startActivity(if(Build.VERSION.SDK_INT>=26) Intent(Settings.ACTION_APP_NOTIFICATION_SETTINGS).putExtra(Settings.EXTRA_APP_PACKAGE,activity.packageName) else Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS,Uri.parse("package:${activity.packageName}")));result.success(null)}
       "consume" -> {val value=pending;pending=null;result.success(value)}
       "show" -> {
         val owner=call.argument<String>("owner")?:""
         if(!valid(owner)||prefs.getString("active","")!=owner||!enabled())result.success(false)
         else {
           val click=PendingIntent.getActivity(activity,ID,Intent(activity,MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_CLEAR_TOP).putExtra(EXTRA,owner),PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
           val notification=NotificationCompat.Builder(activity,CHANNEL).setSmallIcon(activity.applicationInfo.icon).setContentTitle(if(call.argument<Boolean>("test")==true) "校园卡测试提醒" else "校园卡余额不足").setContentText(call.argument<String>("body")?:"").setContentIntent(click).setAutoCancel(true).setVisibility(NotificationCompat.VISIBILITY_PRIVATE).build()
           NotificationManagerCompat.from(activity).notify(ID,notification);result.success(true)
         }
       }
       else -> result.notImplemented()
     }}catch(_:Exception){result.error("campus_card_alert_failed","无法发送校园卡提醒",null)}
   }
 }
 private fun ensureChannel(){if(Build.VERSION.SDK_INT>=26)(activity.getSystemService(NotificationManager::class.java)).createNotificationChannel(NotificationChannel(CHANNEL,"校园卡余额提醒",NotificationManager.IMPORTANCE_HIGH))}
 private fun enabled():Boolean {if(!NotificationManagerCompat.from(activity).areNotificationsEnabled())return false;return Build.VERSION.SDK_INT<26||activity.getSystemService(NotificationManager::class.java).getNotificationChannel(CHANNEL)?.importance!=NotificationManager.IMPORTANCE_NONE}
 fun acceptIntent(intent:Intent?,notify:Boolean=true){val owner=intent?.getStringExtra(EXTRA)?:return;intent.removeExtra(EXTRA);if(!valid(owner))return;pending=owner;if(notify)channel.invokeMethod("open",owner)}
 companion object {const val EXTRA="campusCardAlertOwner";private const val CHANNEL="campus_card_balance_v1";private const val ID=4821;private fun valid(value:String)=Regex("^[a-f0-9]{64}$").matches(value)}
}
