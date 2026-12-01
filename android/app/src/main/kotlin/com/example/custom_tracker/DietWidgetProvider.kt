package com.example.custom_tracker

import android.appwidget.AppWidgetManager
import android.content.Context
import android.content.SharedPreferences
import android.net.Uri
import android.view.View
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
        val over = widgetData.getBoolean("diet_over$suffix", false)
        val caloriesPercent = widgetData.getInt("diet_calories_pct$suffix", 0)
        val proteinPercent = widgetData.getInt("diet_protein_pct$suffix", 0)
        appWidgetIds.forEach { id ->
            val views = RemoteViews(context.packageName, R.layout.widget_diet).apply {
                setTextViewText(R.id.diet_headline, widgetData.getString("diet_headline$suffix", "--"))
                setTextViewText(
                    R.id.diet_headline_label,
                    widgetData.getString("diet_headline_label$suffix", null)
                        ?: context.getString(R.string.widget_diet_default_label),
                )
                setTextViewText(R.id.diet_calories, widgetData.getString("diet_calories$suffix", ""))
                setTextViewText(R.id.diet_protein, widgetData.getString("diet_protein$suffix", ""))
                setProgressBar(R.id.diet_calories_bar, 100, caloriesPercent, false)
                setProgressBar(R.id.diet_calories_bar_over, 100, caloriesPercent, false)
                setViewVisibility(R.id.diet_calories_bar, if (over) View.GONE else View.VISIBLE)
                setViewVisibility(R.id.diet_calories_bar_over, if (over) View.VISIBLE else View.GONE)
                setProgressBar(R.id.diet_protein_bar, 100, proteinPercent, false)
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
