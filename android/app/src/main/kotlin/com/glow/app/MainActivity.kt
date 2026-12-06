package com.glow.app

import android.content.Intent
import android.os.Bundle
import com.glow.app.widget.GlowWidgetProvider
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

/**
 * 必须继承 FlutterFragmentActivity，而不是 FlutterActivity。
 *
 * Health Connect 的权限弹窗走 registerForActivityResult()，
 * 它要求宿主 Activity 是 ComponentActivity —— FlutterActivity 不是，
 * 结果会是「权限对话框根本不出现、requestAuthorization 静默返回 false」。
 * 这个失败看起来极像「Play 审核没过」，实际只是 Activity 类型不对。
 *
 * 这里额外挂了一条 MethodChannel，用于「数据变了，刷新桌面小组件」。
 * 小组件本身直接读同一个 SQLite（不经过 Flutter），
 * 所以通道只传递「去重画」这一条无参指令，不需要序列化任何数据。
 */
class MainActivity : FlutterFragmentActivity() {

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, WIDGET_CHANNEL)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "refresh" -> {
                        // 小组件渲染要查库，放到工作线程，别卡住 UI 帧。
                        Thread {
                            GlowWidgetProvider.refreshAll(applicationContext)
                        }.start()
                        result.success(null)
                    }
                    else -> result.notImplemented()
                }
            }
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        // 冷启动就要重画一次：用户可能刚在别处改了系统语言或主题，
        // 小组件的 values-night / values-<lang> 资源需要重新解析。
        refreshWidgetsAsync()
    }

    private fun refreshWidgetsAsync() {
        Thread {
            GlowWidgetProvider.refreshAll(applicationContext)
        }.start()
    }

    companion object {
        private const val WIDGET_CHANNEL = "com.glow.app/widget"
    }
}
