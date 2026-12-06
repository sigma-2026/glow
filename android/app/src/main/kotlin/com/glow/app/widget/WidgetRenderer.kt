package com.glow.app.widget

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.os.Bundle
import android.view.View
import android.widget.RemoteViews
import com.glow.app.R
import java.util.Locale

/**
 * 把 [WidgetData.Snapshot] 渲染成不同尺寸的 RemoteViews。
 *
 * **Responsive 的做法**：不是把同一张布局拉伸，而是按当前宽高挑一套
 * 专门为那个尺寸排过版的布局（2×2 / 3×2 / 4×2 / 4×4 / 4×1）。
 * 每个布局里的元素取舍不同 —— 2×2 放不下五行，4×1 放不下第二行。
 * 拉伸同一张布局只会得到「全都变小」，那在桌面上一眼就读不出来。
 *
 * **尺寸口径**：`OPTION_APPWIDGET_MIN_WIDTH` 在竖屏是宽度、横屏是高度，
 * 所以「宽」永远取 MAX_WIDTH、「高」永远取 MAX_HEIGHT —— 这是
 * AppWidgetManager 的既有约定，两个方向下都能得到正确的横竖关系。
 *
 * **RemoteViews 的硬限制（踩过的坑，改动前务必读）**：
 * 1. 布局里只能用白名单视图：FrameLayout / LinearLayout / RelativeLayout /
 *    GridLayout、TextView、ImageView、Button、ProgressBar、Chronometer 等。
 *    `Space` 和裸 `View` **不在**白名单里，inflate 会直接崩 ——
 *    占位一律用零尺寸的 LinearLayout。
 * 2. 只能调用带 `@RemotableViewMethod` 的方法。`setProgressDrawable`
 *    看着像普通 setter，实际会抛 ActionException；改色只能换一整套
 *    布局里的另一条进度条（见 plant_progress_done）。
 * 3. 给「当前布局里不存在」的 id 排任何动作，都会在 apply 时抛异常。
 *    所以绑定必须按 [Variant] 分支，不能统一写一遍再靠 try/catch。
 */
object WidgetRenderer {

    private const val REQ_OPEN_APP = 1001

    /** 尺寸门槛（dp）。取 Android 官方单元格换算后的中间值。 */
    private const val W_3COL = 180
    private const val W_4COL = 250
    private const val H_TALL = 180

    /** 五种排版。每个变体可用的控件集合不同，绑定必须据此分支。 */
    private enum class Variant(
        val layoutId: Int,
        val hasPlantTile: Boolean,
        val hasPlantProgress: Boolean,
        val hasPlantName: Boolean,
        val hasPlantLabel: Boolean,
        val hasWeight: Boolean,
        val hasWeightLabel: Boolean,
        val hasModuleRow: Boolean,
        val hasModuleList: Boolean,
        val hasPill: Boolean
    ) {
        STRIP(
            R.layout.glow_widget_4x1,
            hasPlantTile = true, hasPlantProgress = false, hasPlantName = true,
            hasPlantLabel = true, hasWeight = true, hasWeightLabel = false,
            hasModuleRow = false, hasModuleList = false, hasPill = true
        ),
        SMALL(
            R.layout.glow_widget_2x2,
            hasPlantTile = true, hasPlantProgress = true, hasPlantName = false,
            hasPlantLabel = true, hasWeight = true, hasWeightLabel = true,
            hasModuleRow = false, hasModuleList = false, hasPill = true
        ),
        TALL(
            R.layout.glow_widget_3x2,
            hasPlantTile = true, hasPlantProgress = true, hasPlantName = false,
            hasPlantLabel = false, hasWeight = true, hasWeightLabel = true,
            hasModuleRow = true, hasModuleList = false, hasPill = true
        ),
        WIDE(
            R.layout.glow_widget_4x2,
            hasPlantTile = true, hasPlantProgress = true, hasPlantName = false,
            hasPlantLabel = true, hasWeight = true, hasWeightLabel = true,
            hasModuleRow = false, hasModuleList = true, hasPill = true
        ),
        BIG(
            R.layout.glow_widget_4x4,
            hasPlantTile = true, hasPlantProgress = true, hasPlantName = false,
            hasPlantLabel = true, hasWeight = true, hasWeightLabel = true,
            hasModuleRow = false, hasModuleList = true, hasPill = true
        );
    }

    fun render(context: Context, appWidgetId: Int): RemoteViews {
        val snapshot = WidgetData.load(context)
        val strings = WidgetStrings.forContext(context, snapshot.locale)
        val options = appWidgetOptions(context, appWidgetId)
        val width = options.getInt(AppWidgetManager.OPTION_APPWIDGET_MAX_WIDTH, 250)
        val height = options.getInt(AppWidgetManager.OPTION_APPWIDGET_MAX_HEIGHT, 110)
        return renderWith(context, snapshot, strings, variantFor(width, height))
    }

    /** 开发预览用：给定尺寸直接渲染，不依赖真实的小组件实例。 */
    fun renderPreview(context: Context, width: Int, height: Int): RemoteViews {
        val snapshot = WidgetData.load(context)
        val strings = WidgetStrings.forContext(context, snapshot.locale)
        return renderWith(context, snapshot, strings, variantFor(width, height))
    }

    private fun variantFor(width: Int, height: Int): Variant = when {
        // 40dp 窄条：只留一行
        height < 90 -> Variant.STRIP
        // 2×2 或更小：植物 + 进度
        width < W_3COL && height < H_TALL -> Variant.SMALL
        // 4×4 及以上：完整仪表盘
        width >= W_4COL && height >= H_TALL -> Variant.BIG
        // 4×2：三列
        width >= W_4COL -> Variant.WIDE
        // 3×2 与所有其它中间态
        else -> Variant.TALL
    }

    private fun renderWith(
        context: Context,
        snapshot: WidgetData.Snapshot,
        strings: WidgetStrings,
        variant: Variant
    ): RemoteViews {
        val views = RemoteViews(context.packageName, variant.layoutId)
        bindPill(context, views, variant, snapshot)
        bindPlant(context, views, variant, snapshot, strings)
        bindWeight(context, views, variant, snapshot, strings)
        bindModules(context, views, variant, snapshot, strings)
        views.setOnClickPendingIntent(R.id.widget_root, openAppPendingIntent(context))
        return views
    }

    // ---------- 绑定 ----------

    private fun bindPill(
        context: Context,
        views: RemoteViews,
        variant: Variant,
        snapshot: WidgetData.Snapshot
    ) {
        if (!variant.hasPill) return
        views.setTextViewText(R.id.progress_pill, "${snapshot.done}/${snapshot.total}")
        // 满额时换成运动绿（与 App 里「今天全部完成」同一语义）
        if (snapshot.total > 0 && snapshot.done == snapshot.total) {
            views.setTextColor(R.id.progress_pill, context.getColor(R.color.glow_success))
        }
    }

    private fun bindPlant(
        context: Context,
        views: RemoteViews,
        variant: Variant,
        snapshot: WidgetData.Snapshot,
        strings: WidgetStrings
    ) {
        val plant = snapshot.plant
        if (plant == null) {
            // 空花盆：灰底 + 引导文案，让空状态看起来像「等着被种下」
            views.setInt(R.id.plant_tile, "setBackgroundResource", R.drawable.widget_empty_pot)
            views.setViewVisibility(R.id.plant_image, View.GONE)
            if (variant.hasPlantLabel) {
                views.setTextViewText(R.id.plant_label, strings.noPlant)
            }
            if (variant.hasPlantName) {
                views.setTextViewText(R.id.plant_name, strings.noPlant)
            }
            if (variant.hasPlantProgress) {
                views.setViewVisibility(R.id.plant_progress, View.GONE)
                views.setViewVisibility(R.id.plant_progress_done, View.GONE)
            }
            return
        }

        // 植物图：物种 + 阶段 → VectorDrawable
        val resId = context.resources.getIdentifier(
            "plant_${plant.species}_${plant.stage}",
            "drawable",
            context.packageName
        )
        if (resId != 0) {
            views.setViewVisibility(R.id.plant_image, View.VISIBLE)
            views.setImageViewResource(R.id.plant_image, resId)
        }

        if (variant.hasPlantLabel) {
            views.setTextViewText(
                R.id.plant_label,
                String.format(strings.dayProgress, plant.grown, plant.target)
            )
        }
        if (variant.hasPlantName) {
            views.setTextViewText(
                R.id.plant_name, speciesName(context, plant.species, strings)
            )
        }
        if (variant.hasPlantProgress) {
            // 两条进度条叠放，同一时刻只显示一条：
            // 常规用绿色，长成后换成成功色（RemoteViews 不能改 drawable，
            // 只能靠切换两条预置好的进度条）。
            if (plant.mature) {
                views.setViewVisibility(R.id.plant_progress, View.GONE)
                views.setViewVisibility(R.id.plant_progress_done, View.VISIBLE)
                views.setProgressBar(R.id.plant_progress_done, plant.target, plant.target, false)
            } else {
                views.setViewVisibility(R.id.plant_progress_done, View.GONE)
                views.setViewVisibility(R.id.plant_progress, View.VISIBLE)
                views.setProgressBar(R.id.plant_progress, plant.target, plant.grown, false)
            }
        }
    }

    private fun bindWeight(
        context: Context,
        views: RemoteViews,
        variant: Variant,
        snapshot: WidgetData.Snapshot,
        strings: WidgetStrings
    ) {
        if (!variant.hasWeight) return
        val weight = snapshot.weight
        if (weight == null) {
            // 没有体重时主数值留空，只在小标签写「未记录」。
            // 不要写成「—」：Inter Tight 的 em dash 在 30sp 下会被渲染成
            // 一条粗黑杠；也不要写成「未记录」四个字——它在 30sp 下会
            // 挤爆中间那一列，还会被截成「Not」。留空是最干净的表达。
            views.setTextViewText(R.id.weight_value, "")
            if (variant.hasWeightLabel) {
                views.setTextViewText(R.id.weight_label, strings.weight)
            }
            return
        }
        if (variant.hasWeight) views.setViewVisibility(R.id.weight_unit, View.VISIBLE)
        views.setTextViewText(R.id.weight_value, formatWeight(weight))
        if (variant.hasWeightLabel) {
            views.setTextViewText(R.id.weight_label, strings.weight)
        }
    }

    private fun bindModules(
        context: Context,
        views: RemoteViews,
        variant: Variant,
        snapshot: WidgetData.Snapshot,
        strings: WidgetStrings
    ) {
        if (variant.hasModuleRow) {
            views.removeAllViews(R.id.module_row)
            for (key in MODULE_ORDER) {
                val state = snapshot.modules[key] ?: continue
                val row = RemoteViews(context.packageName, R.layout.widget_module_dot)
                // 色点用模块本色：实心=已记，空心=未记。
                // 3×2 太窄放不下名字，颜色本身就是模块身份。
                row.setInt(
                    R.id.module_dot, "setBackgroundResource",
                    if (state.done) moduleDotDrawable(key) else R.drawable.widget_dot_idle
                )
                views.addView(R.id.module_row, row)
            }
        }
        if (variant.hasModuleList) {
            views.removeAllViews(R.id.module_list)
            for (key in MODULE_ORDER) {
                val state = snapshot.modules[key] ?: continue
                val row = RemoteViews(context.packageName, R.layout.widget_module_row)
                row.setTextViewText(R.id.module_name, moduleLabel(key, strings))
                row.setTextViewText(R.id.module_state, stateText(key, state, strings))
                row.setInt(
                    R.id.module_dot, "setBackgroundResource",
                    if (state.done) R.drawable.widget_dot_done else R.drawable.widget_dot_idle
                )
                row.setTextColor(
                    R.id.module_state,
                    context.getColor(
                        if (state.done) R.color.glow_exercise else R.color.glow_ink_tertiary
                    )
                )
                views.addView(R.id.module_list, row)
            }
        }
    }

    // ---------- 文案 ----------

    private fun moduleLabel(key: String, strings: WidgetStrings): String = when (key) {
        "weight" -> strings.weight
        "meal" -> strings.meal
        "exercise" -> strings.exercise
        "sleep" -> strings.sleep
        else -> strings.water
    }

    /**
     * 模块状态。
     *
     * 4×2 的右列只有 62dp，整句「Not recorded」会把模块名挤成「Sle…」。
     * 所以用**有语义的极短记号**，不牺牲可读性：
     *   ✓  已达标 / 已记录      ·  未记录      3  笔数
     * 颜色的作用同样重要（绿色=达成，灰色=未记录），与首页一致。
     */
    private fun stateText(
        key: String,
        state: WidgetData.ModuleState,
        strings: WidgetStrings
    ): String = when (key) {
        "sleep", "water" -> when {
            !state.recorded -> "·"
            state.done -> "✓"
            else -> "—"
        }
        // 体重数值在上方已经用大字显示，这里只给小标记，
        // 否则「Weig…」会被数字挤成截断（真机截图确认）
        "weight" -> if (state.value != null) "" else "·"
        else -> if (state.count > 0) "${state.count}" else "·"
    }

    /** 模块实心色点的 drawable（每个模块一个颜色，与 glow_tokens 对应）。 */
    private fun moduleDotDrawable(key: String): Int = when (key) {
        "weight" -> R.drawable.widget_dot_weight
        "meal" -> R.drawable.widget_dot_meal
        "exercise" -> R.drawable.widget_dot_exercise
        "sleep" -> R.drawable.widget_dot_sleep
        else -> R.drawable.widget_dot_water
    }

    private fun speciesName(context: Context, id: String, strings: WidgetStrings): String =
        when (id) {
            "mint" -> context.getString(R.string.plant_mint)
            "rosemary" -> context.getString(R.string.plant_rosemary)
            else -> context.getString(R.string.plant_basil)
        }

    /** 体重格式：始终 1 位小数，与 App 的 AppNumberFormat.decimal1 对齐。 */
    private fun formatWeight(value: Double): String =
        String.format(Locale.getDefault(), "%.1f", value)

    // ---------- Intent ----------

    private fun openAppPendingIntent(context: Context): PendingIntent {
        val intent = Intent(context, Class.forName("com.glow.app.MainActivity")).apply {
            action = Intent.ACTION_MAIN
            addCategory(Intent.CATEGORY_LAUNCHER)
            flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP
        }
        return PendingIntent.getActivity(
            context, REQ_OPEN_APP, intent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )
    }

    // ---------- 工具 ----------

    private fun appWidgetOptions(context: Context, appWidgetId: Int): Bundle = try {
        AppWidgetManager.getInstance(context).getAppWidgetOptions(appWidgetId)
    } catch (_: Throwable) {
        Bundle()
    }

    private val MODULE_ORDER = listOf("meal", "exercise", "sleep", "water", "weight")

    /** 供 AppWidgetProvider 复用的「所有实例」入口。 */
    fun componentName(context: Context): ComponentName =
        ComponentName(context, GlowWidgetProvider::class.java)
}
