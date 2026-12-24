package app.louid.poketracker

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.graphics.BitmapFactory
import android.widget.RemoteViews

open class HuntWidget : AppWidgetProvider() {
    override fun onUpdate(context: Context, manager: AppWidgetManager, ids: IntArray) = refresh(context)
    companion object {
        fun refresh(context: Context) {
            val manager = AppWidgetManager.getInstance(context)
            val providers = listOf(HuntWidget::class.java, BigNumberWidget::class.java, ChanceWidget::class.java,
                WideHuntWidget::class.java, ThreeHuntsWidget::class.java)
            val prefs = context.getSharedPreferences("hunt_widget", Context.MODE_PRIVATE)
            fun launch(key: String, request: Int): PendingIntent {
                val intent = Intent(context, MainActivity::class.java).putExtra("hunt", prefs.getString(key, null))
                    .addFlags(Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_CLEAR_TOP)
                return PendingIntent.getActivity(context, request, intent,
                    PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT)
            }
            for (provider in providers) {
                val ids = manager.getAppWidgetIds(ComponentName(context, provider))
                if (ids.isEmpty()) continue
                if (provider == ThreeHuntsWidget::class.java) {
                    val rows = RemoteViews(context.packageName, R.layout.three_hunts)
                    listOf(R.id.firstHunt, R.id.secondHunt, R.id.thirdHunt).forEachIndexed { i, row ->
                        rows.setTextViewText(row, prefs.getString("label$i", if (i == 0) "PokeTracker" else ""))
                        rows.setInt(row, "setBackgroundColor", prefs.getString("bg$i", null)?.toLongOrNull()?.toInt() ?: 0xff171d2c.toInt())
                        rows.setOnClickPendingIntent(row, launch("id$i", 20 + i))
                    }
                    manager.updateAppWidget(ids, rows)
                    continue
                }
                val view = RemoteViews(context.packageName, R.layout.hunt_widget)
                view.setInt(R.id.huntRoot, "setBackgroundColor", prefs.getString("background", null)?.toLongOrNull()?.toInt() ?: 0xff171d2c.toInt())
                view.setTextViewText(R.id.huntTitle, prefs.getString("title", "PokeTracker"))
                view.setTextViewText(R.id.huntCount, prefs.getString("count", ""))
                view.setTextViewText(R.id.huntGame, prefs.getString("game", ""))
                view.setTextColor(R.id.huntGame, prefs.getString("color", null)?.toLongOrNull()?.toInt() ?: -1)
                val image = prefs.getString("image", null)?.let { BitmapFactory.decodeFile(it) }
                if (image != null) view.setImageViewBitmap(R.id.huntSprite, image)
                else view.setImageViewResource(R.id.huntSprite, R.mipmap.ic_launcher)
                when (provider) {
                    BigNumberWidget::class.java -> {
                        view.setViewVisibility(R.id.huntSprite, android.view.View.GONE)
                        view.setTextViewTextSize(R.id.huntCount, android.util.TypedValue.COMPLEX_UNIT_SP, 34f)
                    }
                    WideHuntWidget::class.java -> view.setTextViewText(R.id.huntCount,
                        listOfNotNull(prefs.getString("count", null), prefs.getString("chance", null)).joinToString("  ·  "))
                    ChanceWidget::class.java -> {
                        view.setTextViewText(R.id.huntCount, prefs.getString("chance", ""))
                        val bitmap = android.graphics.Bitmap.createBitmap(144, 144, android.graphics.Bitmap.Config.ARGB_8888)
                        val canvas = android.graphics.Canvas(bitmap)
                        val pen = android.graphics.Paint(android.graphics.Paint.ANTI_ALIAS_FLAG).apply {
                            style = android.graphics.Paint.Style.STROKE
                            strokeWidth = 12f
                            color = 0x44ffffff
                        }
                        canvas.drawCircle(72f, 72f, 62f, pen)
                        pen.color = 0xffffe294.toInt()
                        canvas.drawArc(10f, 10f, 134f, 134f, -90f, (prefs.getString("ratio", "0")?.toFloatOrNull() ?: 0f) * .36f, false, pen)
                        view.setImageViewBitmap(R.id.huntSprite, bitmap)
                    }
                }
                view.setOnClickPendingIntent(R.id.huntRoot, launch("id", 14))
                manager.updateAppWidget(ids, view)
            }
        }
    }
}

class BigNumberWidget : HuntWidget()
class ChanceWidget : HuntWidget()
class WideHuntWidget : HuntWidget()
class ThreeHuntsWidget : HuntWidget()
