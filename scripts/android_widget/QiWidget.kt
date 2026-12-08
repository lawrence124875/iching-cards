package __PKG__

import android.app.AlarmManager
import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Paint
import android.graphics.RectF
import android.os.Build
import android.view.View
import android.widget.RemoteViews
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.text.SimpleDateFormat
import java.util.Calendar
import java.util.Date
import java.util.Locale

/**
 * 今日一卦桌面小工具（0.14.0，只有 Android）。由 scripts/patch_android.sh 複製進 flutter create 產生的專案。
 * 資料由 Dart 端（lib/features/daily/home_widget_sync.dart）經 MethodChannel `qiangua/widget` 寫入 SharedPreferences；
 * 小工具只比對日期：存的日期不是今天就顯示「翻開今天的卦」，隔天零點（鬧鐘，非精確）自動重畫。
 * 不用 home_widget 套件，免得拉高 compileSdk。
 */
class QiWidgetProvider : AppWidgetProvider() {
    override fun onUpdate(context: Context, manager: AppWidgetManager, ids: IntArray) {
        QiWidget.render(context, manager, ids)
    }

    override fun onReceive(context: Context, intent: Intent) {
        super.onReceive(context, intent)
        when (intent.action) {
            QiWidget.ACTION_MIDNIGHT, Intent.ACTION_TIME_CHANGED, Intent.ACTION_TIMEZONE_CHANGED,
            Intent.ACTION_DATE_CHANGED, Intent.ACTION_MY_PACKAGE_REPLACED -> QiWidget.refresh(context)
        }
    }

    override fun onDisabled(context: Context) {
        val am = context.getSystemService(Context.ALARM_SERVICE) as AlarmManager
        am.cancel(QiWidget.midnightIntent(context))
    }
}

object QiWidget {
    const val ACTION_MIDNIGHT = "qiangua.widget.MIDNIGHT"
    const val EXTRA_OPEN = "qiangua_open"
    private const val PREFS = "qiangua_widget"
    private var channel: MethodChannel? = null
    private var pendingOpen: String? = null

    private fun today(): String = SimpleDateFormat("yyyy-MM-dd", Locale.US).format(Date())

    fun refresh(context: Context) {
        val manager = AppWidgetManager.getInstance(context)
        val ids = manager.getAppWidgetIds(ComponentName(context, QiWidgetProvider::class.java))
        if (ids.isNotEmpty()) render(context, manager, ids)
    }

    fun render(context: Context, manager: AppWidgetManager, ids: IntArray) {
        val p = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
        val drawn = p.getString("day", "") == today() && !p.getString("lines", "").isNullOrEmpty()
        val title = p.getString("title", null) ?: context.getString(R.string.qg_widget_label)
        val prompt = p.getString("prompt", null) ?: context.getString(R.string.qg_widget_prompt)
        for (id in ids) {
            val v = RemoteViews(context.packageName, R.layout.qi_widget)
            v.setTextViewText(R.id.qi_widget_title, title)
            if (drawn) {
                v.setViewVisibility(R.id.qi_widget_icon, View.GONE)
                v.setViewVisibility(R.id.qi_widget_lines, View.VISIBLE)
                v.setImageViewBitmap(R.id.qi_widget_lines, linesBitmap(context, p.getString("lines", "")!!))
                v.setTextViewText(R.id.qi_widget_name, p.getString("name", ""))
                val tip = p.getString("tip", "") ?: ""
                v.setTextViewText(R.id.qi_widget_tip, tip)
                v.setViewVisibility(R.id.qi_widget_tip, if (tip.isEmpty()) View.GONE else View.VISIBLE)
            } else {
                v.setViewVisibility(R.id.qi_widget_icon, View.VISIBLE)
                v.setViewVisibility(R.id.qi_widget_lines, View.GONE)
                v.setTextViewText(R.id.qi_widget_name, prompt)
                v.setViewVisibility(R.id.qi_widget_tip, View.GONE)
            }
            v.setOnClickPendingIntent(R.id.qi_widget_root, openIntent(context))
            manager.updateAppWidget(id, v)
        }
        scheduleMidnight(context)
    }

    /** 六爻（由下而上，1 = 陽）畫成圖：不靠系統字型有沒有易經卦符號。 */
    private fun linesBitmap(context: Context, lines: String): Bitmap {
        val d = context.resources.displayMetrics.density
        val w = (56 * d).toInt()
        val h = (60 * d).toInt()
        val bmp = Bitmap.createBitmap(w, h, Bitmap.Config.ARGB_8888)
        val c = Canvas(bmp)
        val paint = Paint(Paint.ANTI_ALIAS_FLAG).apply { color = androidx.core.content.ContextCompat.getColor(context, R.color.qg_widget_gold) }
        val bar = h / 6f * 0.55f
        val gap = (h - bar * 6) / 5f
        val r = bar / 3f
        for (i in 0 until 6) {
            val yang = lines.getOrNull(i) == '1'
            val top = h - (i + 1) * bar - i * gap
            if (yang) {
                c.drawRoundRect(RectF(0f, top, w.toFloat(), top + bar), r, r, paint)
            } else {
                val half = w * 0.42f
                c.drawRoundRect(RectF(0f, top, half, top + bar), r, r, paint)
                c.drawRoundRect(RectF(w - half, top, w.toFloat(), top + bar), r, r, paint)
            }
        }
        return bmp
    }

    private fun openIntent(context: Context): PendingIntent {
        val i = Intent(context, MainActivity::class.java)
            .setAction("qiangua.widget.OPEN_DAILY")
            .putExtra(EXTRA_OPEN, "daily")
            .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP)
        return PendingIntent.getActivity(context, 7101, i, PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
    }

    fun midnightIntent(context: Context): PendingIntent {
        val i = Intent(context, QiWidgetProvider::class.java).setAction(ACTION_MIDNIGHT)
        return PendingIntent.getBroadcast(context, 7102, i, PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
    }

    /** 下一個零點過 1 分鐘重畫（非精確鬧鐘，不需 SCHEDULE_EXACT_ALARM 權限）。 */
    private fun scheduleMidnight(context: Context) {
        val cal = Calendar.getInstance().apply {
            add(Calendar.DAY_OF_YEAR, 1)
            set(Calendar.HOUR_OF_DAY, 0); set(Calendar.MINUTE, 1); set(Calendar.SECOND, 0); set(Calendar.MILLISECOND, 0)
        }
        val am = context.getSystemService(Context.ALARM_SERVICE) as AlarmManager
        try {
            am.set(AlarmManager.RTC, cal.timeInMillis, midnightIntent(context))
        } catch (_: Exception) {
        }
    }

    /** MainActivity.configureFlutterEngine 呼叫：接 Dart 的更新，並記下從小工具開啟的意圖。 */
    fun attach(activity: android.app.Activity, engine: FlutterEngine) {
        takeIntent(activity.intent)
        val ch = MethodChannel(engine.dartExecutor.binaryMessenger, "qiangua/widget")
        channel = ch
        ch.setMethodCallHandler { call, result ->
            when (call.method) {
                "update" -> {
                    val e = activity.getSharedPreferences(PREFS, Context.MODE_PRIVATE).edit()
                    for (k in listOf("day", "lines", "name", "tip", "title", "prompt")) {
                        e.putString(k, call.argument<String>(k) ?: "")
                    }
                    e.apply()
                    refresh(activity.applicationContext)
                    result.success(true)
                }
                "takeLaunch" -> {
                    result.success(pendingOpen)
                    pendingOpen = null
                }
                else -> result.notImplemented()
            }
        }
    }

    /** App 已在執行時點小工具（singleTask → onNewIntent）：直接通知 Dart 開今日一卦。 */
    fun onNewIntent(intent: Intent) {
        val open = intent.getStringExtra(EXTRA_OPEN) ?: return
        intent.removeExtra(EXTRA_OPEN)
        val ch = channel
        if (ch == null) pendingOpen = open else ch.invokeMethod("open", open)
    }

    private fun takeIntent(intent: Intent?) {
        val open = intent?.getStringExtra(EXTRA_OPEN) ?: return
        intent.removeExtra(EXTRA_OPEN)
        pendingOpen = open
    }
}
