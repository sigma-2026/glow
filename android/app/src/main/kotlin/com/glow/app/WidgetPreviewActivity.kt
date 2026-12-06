package com.glow.app

import android.app.Activity
import android.os.Bundle
import android.util.TypedValue
import android.view.View
import android.view.ViewGroup
import android.widget.FrameLayout
import android.widget.Toast
import com.glow.app.widget.WidgetRenderer

/**
 * 仅用于开发验证：把小组件按「目标 dp 尺寸」真实渲染一遍并显示。
 *
 * 为什么需要它：模拟器上的 `cmd appwidget` 没有实现，无法从 adb 直接把
 * 小组件加到 launcher。而小组件的正确性（挑布局、植物图、深色、文案）
 * 必须**看到真实渲染结果**才算验证过 —— 只看代码漏掉过三个 RemoteViews
 * 白名单限制（Space / View / setProgressDrawable），全都是一上真机就崩。
 *
 * 关键点：必须把容器**量成目标 dp**，否则 RemoteViews 会铺满整屏，
 * 尺寸判断就失去意义（这也是第一次预览时布局全错的原因）。
 *
 * 这个 Activity 不导出、不在任何导航里，只能由 adb 显式启动。
 */
class WidgetPreviewActivity : Activity() {

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)

        val widthDp = intent.getIntExtra(EXTRA_WIDTH, 250)
        val heightDp = intent.getIntExtra(EXTRA_HEIGHT, 110)
        val dark = intent.getBooleanExtra(EXTRA_DARK, false)

        if (dark) {
            setTheme(android.R.style.Theme_Material_NoActionBar)
        }

        val views = try {
            WidgetRenderer.renderPreview(this, widthDp, heightDp)
        } catch (t: Throwable) {
            Toast.makeText(this, "render failed: ${t.message}", Toast.LENGTH_LONG).show()
            finish()
            return
        }

        val density = resources.displayMetrics.density
        val wPx = (widthDp * density).toInt()
        val hPx = (heightDp * density).toInt()

        // 外层铺底色模拟桌面，内层严格量成目标尺寸
        val page = FrameLayout(this)
        page.setBackgroundColor(if (dark) 0xFF141414.toInt() else 0xFFFFFBF6.toInt())
        page.setPadding(dp(24), dp(24), dp(24), dp(24))

        val holder = FrameLayout(this)
        page.addView(holder, FrameLayout.LayoutParams(wPx, hPx))

        val inflated = views.apply(this, holder)
        holder.addView(inflated, ViewGroup.LayoutParams(wPx, hPx))
        setContentView(page)
        // 预览容器不是真实 launcher 的 WidgetHostView，尺寸不会自动下发；
        // 显式量一次才能看到「这个尺寸下」的真实排版。
        page.post {
            val w = View.MeasureSpec.makeMeasureSpec(wPx, View.MeasureSpec.EXACTLY)
            val h = View.MeasureSpec.makeMeasureSpec(hPx, View.MeasureSpec.EXACTLY)
            inflated.measure(w, h)
            inflated.layout(0, 0, wPx, hPx)
        }
    }

    private fun dp(value: Int): Int =
        TypedValue.applyDimension(
            TypedValue.COMPLEX_UNIT_DIP, value.toFloat(), resources.displayMetrics
        ).toInt()

    companion object {
        const val EXTRA_WIDTH = "width"
        const val EXTRA_HEIGHT = "height"
        const val EXTRA_DARK = "dark"
    }
}
