package com.glow.app

import android.content.Intent
import android.net.Uri
import android.os.Bundle
import android.provider.Settings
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

    private var launchActionChannel: MethodChannel? = null
    private var pendingLaunchAction: String? = null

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

        // 系统能力桥：目前只有「打开本应用的系统设置页」。
        // 相机权限被永久拒绝后，App 内已无法再次弹出授权框，
        // 用户必须去系统设置里手动开启；这里给一个直达入口，
        // 省得用户自己在设置里翻找「应用 → Glow → 权限」。
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, SYSTEM_CHANNEL)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "openAppSettings" -> {
                        try {
                            val intent = Intent(
                                Settings.ACTION_APPLICATION_DETAILS_SETTINGS,
                                Uri.parse("package:$packageName"),
                            ).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                            startActivity(intent)
                            result.success(true)
                        } catch (e: Exception) {
                            result.error("open_settings_failed", e.message, null)
                        }
                    }
                    else -> result.notImplemented()
                }
            }

        launchActionChannel = MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            LAUNCH_ACTION_CHANNEL,
        ).apply {
            setMethodCallHandler { call, result ->
                when (call.method) {
                    "getInitialAction" -> {
                        val action = pendingLaunchAction
                        pendingLaunchAction = null
                        result.success(action)
                    }
                    else -> result.notImplemented()
                }
            }
        }
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        pendingLaunchAction = extractLaunchAction(intent)
        // 冷启动就要重画一次：用户可能刚在别处改了系统语言或主题，
        // 小组件的 values-night / values-<lang> 资源需要重新解析。
        refreshWidgetsAsync()
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        val action = extractLaunchAction(intent) ?: return
        val channel = launchActionChannel
        if (channel != null) {
            channel.invokeMethod("onAction", action)
        } else {
            pendingLaunchAction = action
        }
    }

    private fun extractLaunchAction(intent: Intent?): String? {
        if (intent == null) return null
        val action = when (intent.action) {
            ACTION_SNAP_MEAL -> "snap_meal"
            ACTION_QUICK_RECORD -> "quick_record"
            else -> intent.getStringExtra(EXTRA_LAUNCH_ACTION)
        }
        if (action != null) {
            if (intent.action == ACTION_SNAP_MEAL || intent.action == ACTION_QUICK_RECORD) {
                intent.action = null
            }
            intent.removeExtra(EXTRA_LAUNCH_ACTION)
        }
        return action
    }

    private fun refreshWidgetsAsync() {
        Thread {
            GlowWidgetProvider.refreshAll(applicationContext)
        }.start()
    }

    companion object {
        private const val WIDGET_CHANNEL = "com.glow.app/widget"
        private const val LAUNCH_ACTION_CHANNEL = "com.glow.app/launch_action"
        private const val SYSTEM_CHANNEL = "com.glow.app/system"
        private const val ACTION_SNAP_MEAL = "com.glow.app.ACTION_SNAP_MEAL"
        private const val ACTION_QUICK_RECORD = "com.glow.app.ACTION_QUICK_RECORD"
        private const val EXTRA_LAUNCH_ACTION = "glow_launch_action"
    }
}
