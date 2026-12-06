package com.dakghori.app

import android.appwidget.AppWidgetManager
import android.content.Context
import android.content.SharedPreferences
import android.net.Uri
import android.widget.RemoteViews
import es.antonborri.home_widget.HomeWidgetLaunchIntent
import es.antonborri.home_widget.HomeWidgetProvider

class DakGhoriWidgetProvider : HomeWidgetProvider() {

    override fun onUpdate(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetIds: IntArray,
        widgetData: SharedPreferences,
    ) {
        val nextTitle =
            widgetData.getString("next_reminder_title", null)
                ?: "Tap mic to add a reminder"
        val nextTime =
            widgetData.getString("next_reminder_time", null)
                ?: "মুখে বলো, ঠিক সময়ে ডাকবে।"

        val launchPendingIntent = HomeWidgetLaunchIntent.getActivity(
            context,
            MainActivity::class.java,
            Uri.parse("dakghori://voice_capture"),
        )

        for (appWidgetId in appWidgetIds) {
            val views = RemoteViews(context.packageName, R.layout.dakghori_widget).apply {
                setTextViewText(R.id.widget_next_title, nextTitle)
                setTextViewText(R.id.widget_next_time, nextTime)
                setOnClickPendingIntent(R.id.widget_mic_button, launchPendingIntent)
                setOnClickPendingIntent(R.id.widget_root, launchPendingIntent)
            }
            appWidgetManager.updateAppWidget(appWidgetId, views)
        }
    }
}
