package io.github.yanmingliu.flutter_ad_topon

import android.app.Activity
import android.content.Context
import io.flutter.embedding.engine.plugins.FlutterPlugin
import io.flutter.embedding.engine.plugins.activity.ActivityAware
import io.flutter.embedding.engine.plugins.activity.ActivityPluginBinding
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.lang.reflect.InvocationTargetException

/// TopOn 调试面板原生 Android 桥接插件。
class FlutterAdTopOnPlugin : FlutterPlugin, ActivityAware, MethodChannel.MethodCallHandler {
    private var debuggerChannel: MethodChannel? = null
    private var activity: Activity? = null

    override fun onAttachedToEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        val channel = MethodChannel(binding.binaryMessenger, "flutter_ad_topon/debugger")
        channel.setMethodCallHandler(this)
        debuggerChannel = channel
    }

    override fun onDetachedFromEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        debuggerChannel?.setMethodCallHandler(null)
        debuggerChannel = null
    }

    override fun onAttachedToActivity(binding: ActivityPluginBinding) {
        activity = binding.activity
    }

    override fun onReattachedToActivityForConfigChanges(binding: ActivityPluginBinding) {
        onAttachedToActivity(binding)
    }

    override fun onDetachedFromActivityForConfigChanges() {
        onDetachedFromActivity()
    }

    override fun onDetachedFromActivity() {
        activity = null
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        if (call.method != "open") {
            result.notImplemented()
            return
        }

        val debugKey = call.arguments as? String
        if (debugKey.isNullOrEmpty()) {
            result.error("MISSING_DEBUG_KEY", "TopOn SDK Debug Key is required", null)
            return
        }

        val currentActivity = activity
        if (currentActivity == null || currentActivity.isFinishing || currentActivity.isDestroyed) {
            result.error("PRESENTER_UNAVAILABLE", "No active Android activity", null)
            return
        }

        // Debug 构建才包含 debugger-ui-tpn，因此通过反射调用保持 Release 构建可编译。
        try {
            val debuggerClass = Class.forName("com.secmtp.sdk.debug.api.ATDebuggerUITest")
            debuggerClass
                .getMethod("showDebuggerUI", Context::class.java, String::class.java)
                .invoke(null, currentActivity, debugKey)
            result.success(null)
        } catch (_: ClassNotFoundException) {
            result.error("DEBUGGER_UNAVAILABLE", "TopOn Debugger UI requires a Debug build", null)
        } catch (error: InvocationTargetException) {
            val cause = error.targetException
            result.error("DEBUGGER_FAILED", cause?.message ?: error.message, null)
        } catch (error: ReflectiveOperationException) {
            result.error("DEBUGGER_FAILED", error.message, null)
        } catch (error: LinkageError) {
            result.error("DEBUGGER_FAILED", error.message, null)
        }
    }
}
