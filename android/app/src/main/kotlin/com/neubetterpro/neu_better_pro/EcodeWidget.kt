package com.neubetterpro.neu_better_pro

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.Context
import android.content.Intent
import android.widget.RemoteViews

/** A launcher only: no QR snapshots, credentials or background network traffic. */
class EcodeWidgetProvider : AppWidgetProvider() {
    override fun onUpdate(context: Context, manager: AppWidgetManager, ids: IntArray) {
        for (id in ids) {
            val intent = Intent(context, MainActivity::class.java).apply {
                flags = Intent.FLAG_ACTIVITY_CLEAR_TOP or Intent.FLAG_ACTIVITY_SINGLE_TOP
                putExtra("openEcode", true)
            }
            val pending = PendingIntent.getActivity(context, 0xEC0D, intent, PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
            val views = RemoteViews(context.packageName, R.layout.widget_ecode)
            views.setOnClickPendingIntent(R.id.ecode_widget_root, pending)
            manager.updateAppWidget(id, views)
        }
    }
}
