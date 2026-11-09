package com.example.custom_tracker

import android.appwidget.AppWidgetManager
import android.content.Context
import android.content.SharedPreferences
import android.net.Uri
import android.widget.RemoteViews
import es.antonborri.home_widget.HomeWidgetLaunchIntent
import es.antonborri.home_widget.HomeWidgetProvider
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale

class DietWidgetProvider : HomeWidgetProvider() {
    override fun onUpdate(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetIds: IntArray,
        widgetData: SharedPreferences,
    ) {
        val today = SimpleDateFormat("yyyy-MM-dd", Locale.US).format(Date())
        val suffix = if (widgetData.getString("diet_day", "") == today) "" else "_empty"
        appWidgetIds.forEach { id ->
            val views = RemoteViews(context.packageName, R.layout.widget_diet).apply {
                setTextViewText(R.id.diet_calories, widgetData.getString("diet_calories$suffix", "Open the app to sync"))
                setTextViewText(R.id.diet_protein, widgetData.getString("diet_protein$suffix", ""))
                setTextViewText(R.id.diet_remaining, widgetData.getString("diet_remaining$suffix", ""))
                setOnClickPendingIntent(
                    R.id.widget_root,
                    HomeWidgetLaunchIntent.getActivity(
                        context,
                        MainActivity::class.java,
                        Uri.parse("customtracker://diary"),
                    ),
                )
            }
            appWidgetManager.updateAppWidget(id, views)
        }
    }
}
