package com.example.custom_tracker

import android.content.Context
import android.content.Intent
import android.widget.RemoteViews
import android.widget.RemoteViewsService
import org.json.JSONArray
import java.util.Calendar

class WorkoutWidgetService : RemoteViewsService() {
    override fun onGetViewFactory(intent: Intent): RemoteViewsFactory = Factory(applicationContext)

    private class Item(val name: String, val scheme: String, val weight: String)

    private class Factory(private val context: Context) : RemoteViewsFactory {
        private var items = emptyList<Item>()

        override fun onCreate() = Unit

        override fun onDataSetChanged() {
            val prefs = context.getSharedPreferences("HomeWidgetPreferences", Context.MODE_PRIVATE)
            val weekday = (Calendar.getInstance().get(Calendar.DAY_OF_WEEK) + 5) % 7 + 1
            val json = prefs.getString("workout_exercises_$weekday", null) ?: "[]"
            items = try {
                val array = JSONArray(json)
                List(array.length()) {
                    val obj = array.getJSONObject(it)
                    Item(obj.optString("n"), obj.optString("s"), obj.optString("w"))
                }
            } catch (e: Exception) {
                emptyList()
            }
        }

        override fun onDestroy() {
            items = emptyList()
        }

        override fun getCount() = items.size

        override fun getViewAt(position: Int): RemoteViews {
            val views = RemoteViews(context.packageName, R.layout.widget_workout_item)
            val item = items.getOrNull(position) ?: return views
            views.setTextViewText(R.id.workout_item_name, item.name)
            views.setTextViewText(R.id.workout_item_scheme, item.scheme)
            views.setTextViewText(R.id.workout_item_weight, item.weight)
            views.setOnClickFillInIntent(R.id.workout_item_root, Intent())
            return views
        }

        override fun getLoadingView(): RemoteViews? = null

        override fun getViewTypeCount() = 1

        override fun getItemId(position: Int) = position.toLong()

        override fun hasStableIds() = true
    }
}
