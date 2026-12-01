package com.example.custom_tracker

import android.appwidget.AppWidgetManager
import android.content.Context
import android.content.Intent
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
        val launch = HomeWidgetLaunchIntent.getActivity(
            context,
            MainActivity::class.java,
            Uri.parse("customtracker://training"),
        )
        appWidgetIds.forEach { id ->
            val adapter = Intent(context, WorkoutWidgetService::class.java).apply {
                putExtra(AppWidgetManager.EXTRA_APPWIDGET_ID, id)
                data = Uri.parse(toUri(Intent.URI_INTENT_SCHEME))
            }
            val views = RemoteViews(context.packageName, R.layout.widget_workout).apply {
                setTextViewText(
                    R.id.workout_title,
                    widgetData.getString("workout_title_$weekday", null)
                        ?: context.getString(R.string.widget_workout_default_title),
                )
                setTextViewText(R.id.workout_subtitle, widgetData.getString("workout_subtitle_$weekday", ""))
                setRemoteAdapter(R.id.workout_list, adapter)
                setEmptyView(R.id.workout_list, R.id.workout_empty)
                setPendingIntentTemplate(R.id.workout_list, launch)
                setOnClickPendingIntent(R.id.widget_root, launch)
            }
            appWidgetManager.updateAppWidget(id, views)
        }
        appWidgetManager.notifyAppWidgetViewDataChanged(appWidgetIds, R.id.workout_list)
    }
}
