package com.example.custom_tracker

import android.appwidget.AppWidgetManager
import android.content.Context
import android.content.SharedPreferences
import android.net.Uri
import android.widget.RemoteViews
import es.antonborri.home_widget.HomeWidgetLaunchIntent
import es.antonborri.home_widget.HomeWidgetProvider

class DietWidgetProvider : HomeWidgetProvider() {
    override fun onUpdate(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetIds: IntArray,
        widgetData: SharedPreferences,
    ) {
        appWidgetIds.forEach { id ->
            val views = RemoteViews(context.packageName, R.layout.widget_diet).apply {
                setTextViewText(R.id.diet_calories, widgetData.getString("diet_calories", "Open the app to sync"))
                setTextViewText(R.id.diet_protein, widgetData.getString("diet_protein", ""))
                setTextViewText(R.id.diet_remaining, widgetData.getString("diet_remaining", ""))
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
