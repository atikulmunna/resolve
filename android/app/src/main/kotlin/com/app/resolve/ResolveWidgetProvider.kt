package com.app.resolve

import android.appwidget.AppWidgetManager
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.SharedPreferences
import android.content.res.Configuration
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.Canvas
import android.graphics.Paint
import android.graphics.Rect
import android.graphics.Typeface
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.os.SystemClock
import android.util.TypedValue
import android.view.View
import android.widget.RemoteViews
import es.antonborri.home_widget.HomeWidgetLaunchIntent
import es.antonborri.home_widget.HomeWidgetPlugin
import es.antonborri.home_widget.HomeWidgetProvider
import java.io.File
import kotlin.math.abs
import kotlin.math.ceil
import kotlin.math.min
import kotlin.math.roundToInt

/// The home-screen widget: the user's tree, the days, and a clock that runs by
/// itself. The days always come from the saved start, so they are right while
/// the app is closed. The pictures of the tree are drawn by the app, one for
/// each of the coming days (see lib/core/widget_bridge.dart).
///
/// Anyone may see it, so it never shows the name of the habit.
class ResolveWidgetProvider : HomeWidgetProvider() {

    override fun onReceive(context: Context, intent: Intent) {
        super.onReceive(context, intent)
        if (intent.action != Intent.ACTION_TIME_CHANGED) return
        val manager = AppWidgetManager.getInstance(context)
        val ids = manager.getAppWidgetIds(ComponentName(context, javaClass))
        onUpdate(context, manager, ids)
    }

    override fun onUpdate(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetIds: IntArray,
        widgetData: SharedPreferences
    ) {
        for (id in appWidgetIds) {
            render(context, appWidgetManager, id, widgetData)
        }
    }

    // Another size may need another layout.
    override fun onAppWidgetOptionsChanged(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetId: Int,
        newOptions: Bundle
    ) {
        render(context, appWidgetManager, appWidgetId, HomeWidgetPlugin.getData(context))
    }

    private fun render(
        context: Context,
        manager: AppWidgetManager,
        id: Int,
        data: SharedPreferences
    ) {
        val (width, height) = sizeOf(context, manager.getAppWidgetOptions(id))
        val layout = when {
            width < 220 -> R.layout.widget_small
            height < 230 -> R.layout.widget_wide
            else -> R.layout.widget_large
        }
        val views = RemoteViews(context.packageName, layout)
        val startedAt = data.getString("startedAtMs", null)?.toLongOrNull() ?: 0L
        if (startedAt > 0L) {
            showStreak(context, views, startedAt, data, layout, width, height)
        } else {
            views.setImageViewBitmap(R.id.widget_tree, null)
            views.setViewVisibility(R.id.widget_number, View.GONE)
            views.setViewVisibility(R.id.widget_time, View.GONE)
            views.setTextViewText(
                R.id.widget_unit, context.getString(R.string.widget_empty)
            )
        }

        fun link(where: String) = HomeWidgetLaunchIntent.getActivity(
            context, ResolveActivity::class.java, Uri.parse("resolve://$where")
        )
        views.setOnClickPendingIntent(android.R.id.background, link("open"))
        if (layout != R.layout.widget_small) {
            views.setOnClickPendingIntent(R.id.widget_breathe, link("panic"))
        }
        manager.updateAppWidget(id, views)
    }

    private fun showStreak(
        context: Context,
        views: RemoteViews,
        startedAt: Long,
        data: SharedPreferences,
        layout: Int,
        width: Float,
        height: Float
    ) {
        val elapsed = (System.currentTimeMillis() - startedAt).coerceAtLeast(0L)
        val days = elapsed / DAY

        // Android may reuse the views from before there was a streak.
        views.setViewVisibility(R.id.widget_number, View.VISIBLE)
        views.setViewVisibility(R.id.widget_time, View.VISIBLE)
        views.setImageViewBitmap(
            R.id.widget_tree, tree(context, data.getString("pictures", null), days)
        )

        // The number grows with the widget. In dp: how high it is, the width it
        // shares, and how wide the text beside it is for each dp of its size.
        val (tall, column, beside) = when (layout) {
            R.layout.widget_small ->
                Triple((height * .2f).coerceIn(24f, 36f), width - 28f, DAYS)
            R.layout.widget_wide ->
                Triple((height * .24f).coerceIn(32f, 50f), (width - 38f) * .53f, CLOCK)
            else -> Triple((height * .15f).coerceIn(44f, 64f), width - 32f, CLOCK)
        }
        val density = context.resources.displayMetrics.density
        val room = column - GAP - beside * 15f
        val number = number(context, days.toString(), tall * density, room * density)
        views.setImageViewBitmap(R.id.widget_number, number)
        val unit = if (days == 1L) "day" else "days"
        views.setContentDescription(R.id.widget_number, "$days $unit")
        views.setTextViewText(R.id.widget_unit, unit)
        // Larger with the phone's own text size, as far as there is space.
        val wanted = (tall * .38f).coerceIn(13f, 20f) *
            context.resources.configuration.fontScale
        val small = min(wanted, (column - GAP - number.width / density) / beside)
        for (line in intArrayOf(R.id.widget_unit, R.id.widget_time)) {
            views.setTextViewTextSize(line, TypedValue.COMPLEX_UNIT_DIP, small)
        }

        // Android counts the seconds from here on. If the next drawing comes late,
        // it runs on past 24 hours, which is still the truth.
        val base = SystemClock.elapsedRealtime() - elapsed % DAY
        views.setChronometer(R.id.widget_time, base, null, true)
    }

    /// In dp, for the way the phone is held.
    private fun sizeOf(context: Context, options: Bundle): Pair<Float, Float> {
        val upright = context.resources.configuration.orientation !=
            Configuration.ORIENTATION_LANDSCAPE
        fun of(key: String) = options.getInt(key, 0).toFloat()
        // Not every launcher says so at once: then it's the size it starts with.
        if (of(AppWidgetManager.OPTION_APPWIDGET_MIN_WIDTH) <= 0f) return 275f to 190f
        return if (upright) {
            of(AppWidgetManager.OPTION_APPWIDGET_MIN_WIDTH) to
                of(AppWidgetManager.OPTION_APPWIDGET_MAX_HEIGHT)
        } else {
            of(AppWidgetManager.OPTION_APPWIDGET_MAX_WIDTH) to
                of(AppWidgetManager.OPTION_APPWIDGET_MIN_HEIGHT)
        }
    }

    /// The tree on this day, or the nearest there is: the app may not have been
    /// opened for longer than it drew ahead, or the clock was set back.
    private fun tree(context: Context, folder: String?, days: Long): Bitmap? {
        if (folder == null) return null
        return File(context.filesDir, "widget/$folder").listFiles()
            ?.mapNotNull { file -> file.nameWithoutExtension.toLongOrNull()?.to(file) }
            ?.minByOrNull { (day, _) -> abs(day - days) }
            ?.let { (_, file) -> BitmapFactory.decodeFile(file.path) }
    }

    /// The number in the app's own font, [tall] pixels high and at most [room]
    /// wide.
    private fun number(context: Context, text: String, tall: Float, room: Float): Bitmap {
        val paint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            typeface = font(context)
            color = context.getColor(R.color.widget_ink)
            letterSpacing = -.03f
            textSize = tall / .7f // digits are seven tenths as high as the font size
        }
        val box = Rect()
        paint.getTextBounds(text, 0, text.length, box)
        if (box.width() > room) {
            paint.textSize *= room / box.width()
            paint.getTextBounds(text, 0, text.length, box)
        }
        val picture = Bitmap.createBitmap(
            ceil(box.width() + 2f).roundToInt(),
            ceil(box.height() + 2f).roundToInt(),
            Bitmap.Config.ARGB_8888
        )
        Canvas(picture).drawText(text, 1f - box.left, 1f - box.top, paint)
        return picture
    }

    private fun font(context: Context): Typeface {
        val path = "flutter_assets/assets/fonts/SpaceGrotesk.ttf"
        return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            Typeface.Builder(context.assets, path)
                .setFontVariationSettings("'wght' 500").build()
        } else {
            Typeface.createFromAsset(context.assets, path)
        }
    }

    private companion object {
        const val DAY = 86_400_000L

        /// Between the number and the text beside it.
        const val GAP = 9f

        /// The widths of "days" and of "23:59:59", for a text size of 1.
        const val DAYS = 2.5f
        const val CLOCK = 4.1f
    }
}
