package com.example.custom_tracker

import android.appwidget.AppWidgetManager
import android.content.Context
import android.content.SharedPreferences
import android.net.Uri
import android.widget.RemoteViews
import es.antonborri.home_widget.HomeWidgetLaunchIntent
import es.antonborri.home_widget.HomeWidgetProvider
import java.util.Calendar

class WorkoutWidgetProvider : HomeWidgetProvider() {
    override fun onUpdate(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetIds: IntArray,
        widgetData: SharedPreferences,
    ) {
        val weekday = (Calendar.getInstance().get(Calendar.DAY_OF_WEEK) + 5) % 7 + 1
        appWidgetIds.forEach { id ->
            val views = RemoteViews(context.packageName, R.layout.widget_workout).apply {
                setTextViewText(R.id.workout_title, widgetData.getString("workout_title_$weekday", "Workout"))
                setTextViewText(R.id.workout_body, widgetData.getString("workout_body_$weekday", "Open the app to sync"))
                setOnClickPendingIntent(
                    R.id.widget_root,
                    HomeWidgetLaunchIntent.getActivity(
                        context,
                        MainActivity::class.java,
                        Uri.parse("customtracker://training"),
                    ),
                )
            }
            appWidgetManager.updateAppWidget(id, views)
        }
    }
}
