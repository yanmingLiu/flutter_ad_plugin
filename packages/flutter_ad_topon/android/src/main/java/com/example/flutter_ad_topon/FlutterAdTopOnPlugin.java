package com.example.flutter_ad_topon;

import android.app.Activity;
import android.content.Context;

import com.secmtp.sdk.core.api.ATSDK;

import io.flutter.embedding.engine.plugins.FlutterPlugin;
import io.flutter.embedding.engine.plugins.activity.ActivityAware;
import io.flutter.embedding.engine.plugins.activity.ActivityPluginBinding;
import io.flutter.plugin.common.MethodCall;
import io.flutter.plugin.common.MethodChannel;

import java.lang.reflect.InvocationTargetException;

public final class FlutterAdTopOnPlugin
        implements FlutterPlugin, ActivityAware, MethodChannel.MethodCallHandler {
    private MethodChannel debuggerChannel;
    private Activity activity;

    @Override
    public void onAttachedToEngine(FlutterPluginBinding binding) {
        debuggerChannel = new MethodChannel(binding.getBinaryMessenger(), "flutter_ad_topon/debugger");
        debuggerChannel.setMethodCallHandler(this);
    }

    @Override
    public void onDetachedFromEngine(FlutterPluginBinding binding) {
        debuggerChannel.setMethodCallHandler(null);
        debuggerChannel = null;
    }

    @Override
    public void onAttachedToActivity(ActivityPluginBinding binding) {
        activity = binding.getActivity();
    }

    @Override
    public void onReattachedToActivityForConfigChanges(ActivityPluginBinding binding) {
        onAttachedToActivity(binding);
    }

    @Override
    public void onDetachedFromActivityForConfigChanges() {
        onDetachedFromActivity();
    }

    @Override
    public void onDetachedFromActivity() {
        activity = null;
    }

    @Override
    public void onMethodCall(MethodCall call, MethodChannel.Result result) {
        if (call.method.equals("setLogEnabled")) {
            ATSDK.setNetworkLogDebug(Boolean.TRUE.equals(call.arguments));
            result.success(null);
            return;
        }
        if (!call.method.equals("open")) {
            result.notImplemented();
            return;
        }
        if (!(call.arguments instanceof String) || ((String) call.arguments).isEmpty()) {
            result.error("MISSING_DEBUG_KEY", "TopOn SDK Debug Key is required", null);
            return;
        }
        if (activity == null || activity.isFinishing() || activity.isDestroyed()) {
            result.error("PRESENTER_UNAVAILABLE", "No active Android activity", null);
            return;
        }

        try {
            Class<?> debugger = Class.forName("com.secmtp.sdk.debug.api.ATDebuggerUITest");
            debugger.getMethod("showDebuggerUI", Context.class, String.class)
                    .invoke(null, activity, call.arguments);
            result.success(null);
        } catch (ClassNotFoundException error) {
            result.error("DEBUGGER_UNAVAILABLE", "TopOn Debugger UI requires a Debug build", null);
        } catch (InvocationTargetException error) {
            result.error("DEBUGGER_FAILED", error.getTargetException().getMessage(), null);
        } catch (ReflectiveOperationException | LinkageError error) {
            result.error("DEBUGGER_FAILED", error.getMessage(), null);
        }
    }
}
