package app.louid.poketracker

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.graphics.BitmapFactory
import android.widget.RemoteViews

class HuntWidget : AppWidgetProvider() {
    override fun onUpdate(context: Context, manager: AppWidgetManager, ids: IntArray) = refresh(context)
    companion object {
        fun refresh(context: Context) {
            val manager = AppWidgetManager.getInstance(context)
            val ids = manager.getAppWidgetIds(ComponentName(context, HuntWidget::class.java))
            if (ids.isEmpty()) return
            val prefs = context.getSharedPreferences("hunt_widget", Context.MODE_PRIVATE)
            val view = RemoteViews(context.packageName, R.layout.hunt_widget)
            view.setInt(R.id.huntRoot, "setBackgroundColor", prefs.getString("background", null)?.toLongOrNull()?.toInt() ?: 0xff171d2c.toInt())
            view.setTextViewText(R.id.huntTitle, prefs.getString("title", "PokeTracker"))
            view.setTextViewText(R.id.huntCount, prefs.getString("count", ""))
            view.setTextViewText(R.id.huntGame, prefs.getString("game", ""))
            view.setTextColor(R.id.huntGame, prefs.getString("color", null)?.toLongOrNull()?.toInt() ?: -1)
            val image = prefs.getString("image", null)?.let { BitmapFactory.decodeFile(it) }
            if (image != null) view.setImageViewBitmap(R.id.huntSprite, image)
            else view.setImageViewResource(R.id.huntSprite, R.mipmap.ic_launcher)
            val intent = Intent(context, MainActivity::class.java).putExtra("hunt", prefs.getString("id", null))
                .addFlags(Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_CLEAR_TOP)
            view.setOnClickPendingIntent(R.id.huntRoot, PendingIntent.getActivity(context, 14, intent,
                PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT))
            manager.updateAppWidget(ids, view)
        }
    }
}
