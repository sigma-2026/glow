package com.glow.app.widget

import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.Context
import android.content.Intent
import android.os.Bundle

/**
 * Glow 桌面小组件。
 *
 * 只做三件事：接收系统回调、重画所有实例、在尺寸变化时重挑布局。
 *
 * **不做定时刷新**：`updatePeriodMillis` 设 0 —— 数据变化全部由 App
 * 主动推（见 `WidgetBridge` 与 `MainActivity` 的 MethodChannel）。
 * 30 分钟一次的闹钟只会让「今天记了几项」停在旧值，还会额外耗电；
 * 而跨零点换日由 onUpdate 在设备唤醒时兜住，够用。
 */
class GlowWidgetProvider : AppWidgetProvider() {

    override fun onUpdate(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetIds: IntArray
    ) {
        for (id in appWidgetIds) {
            try {
                appWidgetManager.updateAppWidget(id, WidgetRenderer.render(context, id))
            } catch (t: Throwable) {
                // 单个实例渲染失败不能连累其它实例
            }
        }
    }

    /**
     * 尺寸变化：必须重挑布局。
     *
     * 2×2 与 4×2 的元素取舍完全不同，拉伸同一套布局会得到「全都变小」，
     * 在桌面上一眼读不出来。launcher 在用户拖动边框时会连续回调，
     * 这里每次都重画 —— 渲染只是查一次库 + 拼 RemoteViews，足够轻。
     */
    override fun onAppWidgetOptionsChanged(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetId: Int,
        newOptions: Bundle
    ) {
        try {
            appWidgetManager.updateAppWidget(
                appWidgetId, WidgetRenderer.render(context, appWidgetId)
            )
        } catch (_: Throwable) {
        }
    }

    /**
     * 新增第一个实例：立刻画一次。
     *
     * 系统在 onEnabled 之后还会再发一次 onUpdate，这里是兜底 ——
     * 某些 launcher 在添加时不发 onUpdate，小组件会停在 initialLayout
     * 的空白卡片上，看起来像「加了个坏掉的组件」。
     */
    override fun onEnabled(context: Context) {
        super.onEnabled(context)
        refreshAll(context)
    }

    /** 设备重启 / 应用被强杀后系统会重新发广播，此时重画一遍。 */
    override fun onReceive(context: Context, intent: Intent) {
        super.onReceive(context, intent)
        if (intent.action == ACTION_REFRESH) {
            refreshAll(context)
        }
    }

    companion object {
        /** App 内部广播：数据变了，重画所有实例。 */
        const val ACTION_REFRESH = "com.glow.app.widget.ACTION_REFRESH"

        /** 重画当前所有小组件实例。 */
        fun refreshAll(context: Context) {
            try {
                val manager = AppWidgetManager.getInstance(context)
                val name = WidgetRenderer.componentName(context)
                val ids = manager.getAppWidgetIds(name)
                for (id in ids) {
                    try {
                        manager.updateAppWidget(id, WidgetRenderer.render(context, id))
                    } catch (_: Throwable) {
                    }
                }
            } catch (_: Throwable) {
            }
        }
    }
}
