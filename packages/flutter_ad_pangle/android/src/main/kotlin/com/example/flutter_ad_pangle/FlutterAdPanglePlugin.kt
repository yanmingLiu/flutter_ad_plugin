package com.example.flutter_ad_pangle

import android.app.Activity
import android.content.Context
import android.os.Handler
import android.os.Looper
import com.bytedance.sdk.openadsdk.api.PAGMInitSuccessModel
import com.bytedance.sdk.openadsdk.api.PangleAd
import com.bytedance.sdk.openadsdk.api.init.PAGMConfig
import com.bytedance.sdk.openadsdk.api.init.PAGMSdk
import com.bytedance.sdk.openadsdk.api.init.PAGSdk
import com.bytedance.sdk.openadsdk.api.interstitial.PAGInterstitialAd
import com.bytedance.sdk.openadsdk.api.interstitial.PAGInterstitialAdInteractionCallback
import com.bytedance.sdk.openadsdk.api.interstitial.PAGInterstitialAdLoadCallback
import com.bytedance.sdk.openadsdk.api.interstitial.PAGInterstitialRequest
import com.bytedance.sdk.openadsdk.api.model.PAGAdEcpmInfo
import com.bytedance.sdk.openadsdk.api.model.PAGErrorModel
import com.bytedance.sdk.openadsdk.api.open.PAGAppOpenAd
import com.bytedance.sdk.openadsdk.api.open.PAGAppOpenAdInteractionCallback
import com.bytedance.sdk.openadsdk.api.open.PAGAppOpenAdLoadCallback
import com.bytedance.sdk.openadsdk.api.open.PAGAppOpenRequest
import com.bytedance.sdk.openadsdk.api.reward.PAGRewardItem
import com.bytedance.sdk.openadsdk.api.reward.PAGRewardedAd
import com.bytedance.sdk.openadsdk.api.reward.PAGRewardedAdInteractionCallback
import com.bytedance.sdk.openadsdk.api.reward.PAGRewardedAdLoadCallback
import com.bytedance.sdk.openadsdk.api.reward.PAGRewardedRequest
import io.flutter.embedding.engine.plugins.FlutterPlugin
import io.flutter.embedding.engine.plugins.activity.ActivityAware
import io.flutter.embedding.engine.plugins.activity.ActivityPluginBinding
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import io.flutter.plugin.common.MethodChannel.MethodCallHandler
import io.flutter.plugin.common.MethodChannel.Result
import java.lang.ref.WeakReference
import java.lang.reflect.InvocationTargetException
import java.util.concurrent.atomic.AtomicBoolean
import java.util.concurrent.atomic.AtomicLong

class FlutterAdPanglePlugin :
    FlutterPlugin,
    MethodCallHandler,
    EventChannel.StreamHandler,
    ActivityAware {

    private companion object {
        const val METHOD_CHANNEL_NAME = "flutter_ad_pangle/methods"
        const val EVENT_CHANNEL_NAME = "flutter_ad_pangle/events"
        const val LATE_REVENUE_RETENTION_MS = 30_000L
        const val MIN_APP_OPEN_TIMEOUT_MS = 3_000
        const val TEST_SUITE_CLASS = "com.bytedance.sdk.openadsdk.mtestsuite.api.PAGMTestSuite"
    }

    private sealed class LoadedAdEntry(
        val adHandle: String,
        val adType: String,
        val slotId: String,
    ) {
        abstract val pangleAd: PangleAd
        var network: String? = null
        var shown: Boolean = false
        var dismissed: Boolean = false

        class AppOpen(
            adHandle: String,
            slotId: String,
            val ad: PAGAppOpenAd,
        ) : LoadedAdEntry(adHandle, "open", slotId) {
            override val pangleAd: PangleAd get() = ad
        }

        class Interstitial(
            adHandle: String,
            slotId: String,
            val ad: PAGInterstitialAd,
        ) : LoadedAdEntry(adHandle, "interstitial", slotId) {
            override val pangleAd: PangleAd get() = ad
        }

        class Rewarded(
            adHandle: String,
            slotId: String,
            val ad: PAGRewardedAd,
        ) : LoadedAdEntry(adHandle, "rewarded", slotId) {
            override val pangleAd: PangleAd get() = ad
        }
    }

    private val mainHandler = Handler(Looper.getMainLooper())
    private val generation = AtomicLong(0L)
    private val nextLoadToken = AtomicLong(0L)

    private var applicationContext: Context? = null
    private var activityRef: WeakReference<Activity>? = null
    private var methodChannel: MethodChannel? = null
    private var eventChannel: EventChannel? = null
    private var eventSink: EventChannel.EventSink? = null

    private val adEntries = mutableMapOf<String, LoadedAdEntry>()
    private val loadingTokens = mutableMapOf<String, Long>()
    private val retentionRunnables = mutableMapOf<String, Runnable>()

    override fun onAttachedToEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        applicationContext = binding.applicationContext
        methodChannel = MethodChannel(binding.binaryMessenger, METHOD_CHANNEL_NAME).also {
            it.setMethodCallHandler(this)
        }
        eventChannel = EventChannel(binding.binaryMessenger, EVENT_CHANNEL_NAME).also {
            it.setStreamHandler(this)
        }
    }

    override fun onDetachedFromEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        methodChannel?.setMethodCallHandler(null)
        methodChannel = null
        eventChannel?.setStreamHandler(null)
        eventChannel = null
        eventSink = null
        runOnMain {
            clearAllState()
        }
        applicationContext = null
    }

    override fun onAttachedToActivity(binding: ActivityPluginBinding) {
        activityRef = WeakReference(binding.activity)
    }

    override fun onDetachedFromActivityForConfigChanges() {
        activityRef = null
    }

    override fun onReattachedToActivityForConfigChanges(binding: ActivityPluginBinding) {
        activityRef = WeakReference(binding.activity)
    }

    override fun onDetachedFromActivity() {
        activityRef = null
    }

    override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
        eventSink = events
    }

    override fun onCancel(arguments: Any?) {
        eventSink = null
    }

    override fun onMethodCall(call: MethodCall, rawResult: Result) {
        val result = OnceResult(rawResult, mainHandler)
        when (call.method) {
            "initialize" -> handleInitialize(call, result)
            "loadAd" -> handleLoadAd(call, result)
            "isReady" -> handleIsReady(call, result)
            "showAd" -> handleShowAd(call, result)
            "disposeAd" -> handleDisposeAd(call, result)
            "disposeAll" -> handleDisposeAll(result)
            "showDebugger" -> handleShowDebugger(result)
            else -> result.notImplemented()
        }
    }

    private fun handleInitialize(call: MethodCall, result: OnceResult) {
        val context = applicationContext
        if (context == null) {
            result.error("NO_CONTEXT", "Application context is not available", null)
            return
        }
        val appId = (call.argument<String>("appId") ?: "").trim()
        if (appId.isEmpty()) {
            result.error("INVALID_ARGS", "appId is required", null)
            return
        }
        val logEnabled = call.argument<Boolean>("logEnabled") ?: false
        val privacy = call.argument<Map<*, *>>("privacy")

        runOnMain {
            val builder = PAGMConfig.Builder()
                .appId(appId)
                .debugLog(logEnabled)

            if (privacy != null) {
                (privacy["childDirected"] as? Number)?.toInt()?.let {
                    builder.setChildDirected(it)
                }
                (privacy["gdprConsent"] as? Number)?.toInt()?.let {
                    builder.setGDPRConsent(it)
                }
                (privacy["doNotSell"] as? Number)?.toInt()?.let {
                    builder.setDoNotSell(it)
                }
                (privacy["paConsent"] as? Number)?.toInt()?.let {
                    builder.setPAConsent(it)
                }
            }

            PAGMSdk.init(
                context,
                builder.build(),
                object : PAGMSdk.PAGMInitCallback {
                    override fun success(model: PAGMInitSuccessModel?) {
                        result.success(
                            mapOf(
                                "sdkVersion" to PAGSdk.getSDKVersion(),
                                "mediationVersion" to PAGMSdk.getMSDKVersion(),
                                "isMediationWorkable" to PAGMSdk.isWorkable(context),
                            ),
                        )
                    }

                    override fun fail(error: PAGErrorModel?) {
                        val code = error?.errorCode?.toString() ?: "INIT_FAILED"
                        val message = error?.errorMessage ?: "PAGMSdk init failed"
                        result.error(code, message, null)
                    }
                },
            )
        }
    }

    private fun handleLoadAd(call: MethodCall, result: OnceResult) {
        val adHandle = (call.argument<String>("adHandle") ?: "").trim()
        val adType = (call.argument<String>("adType") ?: "").trim()
        val slotId = (call.argument<String>("slotId") ?: "").trim()
        val timeoutMs = (call.argument<Number>("timeoutMs"))?.toInt() ?: 0

        if (adHandle.isEmpty() || slotId.isEmpty() || adType.isEmpty()) {
            result.error("INVALID_ARGS", "adHandle, adType, and slotId are required", null)
            return
        }
        if (adType != "open" && adType != "interstitial" && adType != "rewarded") {
            result.error("UNSUPPORTED_AD_TYPE", "Unsupported adType: $adType", null)
            return
        }

        runOnMain {
            val activity = validActivity()
            if (activity == null) {
                result.error("NO_ACTIVITY", "No active Activity available for loading $adType", null)
                return@runOnMain
            }

            val currentGen = generation.get()
            val loadToken = nextLoadToken.incrementAndGet()
            cleanupHandle(adHandle)
            loadingTokens[adHandle] = loadToken

            when (adType) {
                "open" -> {
                    val request = PAGAppOpenRequest(activity).apply {
                        timeout = maxOf(timeoutMs, MIN_APP_OPEN_TIMEOUT_MS)
                    }
                    PAGAppOpenAd.loadAd(
                        slotId,
                        request,
                        object : PAGAppOpenAdLoadCallback {
                            override fun onError(error: PAGErrorModel) {
                                handleLoadFailure(adHandle, currentGen, loadToken, error, result)
                            }

                            override fun onAdLoaded(ad: PAGAppOpenAd?) {
                                if (ad == null) {
                                    handleLoadFailure(adHandle, currentGen, loadToken, null, result)
                                    return
                                }
                                handleLoadSuccess(
                                    LoadedAdEntry.AppOpen(adHandle, slotId, ad),
                                    currentGen,
                                    loadToken,
                                    result,
                                )
                            }
                        },
                    )
                }

                "interstitial" -> {
                    val request = PAGInterstitialRequest(activity)
                    PAGInterstitialAd.loadAd(
                        slotId,
                        request,
                        object : PAGInterstitialAdLoadCallback {
                            override fun onError(error: PAGErrorModel) {
                                handleLoadFailure(adHandle, currentGen, loadToken, error, result)
                            }

                            override fun onAdLoaded(ad: PAGInterstitialAd?) {
                                if (ad == null) {
                                    handleLoadFailure(adHandle, currentGen, loadToken, null, result)
                                    return
                                }
                                handleLoadSuccess(
                                    LoadedAdEntry.Interstitial(adHandle, slotId, ad),
                                    currentGen,
                                    loadToken,
                                    result,
                                )
                            }
                        },
                    )
                }

                "rewarded" -> {
                    val request = PAGRewardedRequest(activity)
                    PAGRewardedAd.loadAd(
                        slotId,
                        request,
                        object : PAGRewardedAdLoadCallback {
                            override fun onError(error: PAGErrorModel) {
                                handleLoadFailure(adHandle, currentGen, loadToken, error, result)
                            }

                            override fun onAdLoaded(ad: PAGRewardedAd?) {
                                if (ad == null) {
                                    handleLoadFailure(adHandle, currentGen, loadToken, null, result)
                                    return
                                }
                                handleLoadSuccess(
                                    LoadedAdEntry.Rewarded(adHandle, slotId, ad),
                                    currentGen,
                                    loadToken,
                                    result,
                                )
                            }
                        },
                    )
                }
            }
        }
    }

    private fun handleLoadSuccess(
        entry: LoadedAdEntry,
        requestGen: Long,
        loadToken: Long,
        result: OnceResult,
    ) {
        runOnMain {
            val activeToken = loadingTokens[entry.adHandle]
            if (applicationContext == null ||
                requestGen != generation.get() ||
                activeToken != loadToken
            ) {
                result.error("CANCELLED", "Ad handle disposed before load completed", null)
                return@runOnMain
            }
            loadingTokens.remove(entry.adHandle)

            val ecpmInfo: PAGAdEcpmInfo? = entry.pangleAd.winEcpm
            entry.network = normalizeNetwork(ecpmInfo?.adnName)
            adEntries[entry.adHandle] = entry
            result.success(
                mapOf(
                    "network" to entry.network,
                    "revenue" to ecpmInfo?.revenue,
                    "currency" to ecpmInfo?.currency,
                ),
            )
        }
    }

    private fun handleLoadFailure(
        adHandle: String,
        requestGen: Long,
        loadToken: Long,
        error: PAGErrorModel?,
        result: OnceResult,
    ) {
        runOnMain {
            if (requestGen == generation.get() && loadingTokens[adHandle] == loadToken) {
                loadingTokens.remove(adHandle)
            }
            val code = error?.errorCode?.toString() ?: "LOAD_FAILED"
            val message = error?.errorMessage ?: "Failed to load Pangle ad"
            result.error(code, message, null)
        }
    }

    private fun handleIsReady(call: MethodCall, result: OnceResult) {
        val adHandle = (call.argument<String>("adHandle") ?: "").trim()
        if (adHandle.isEmpty()) {
            result.success(false)
            return
        }
        runOnMain {
            val entry = adEntries[adHandle]
            val ready = entry != null && !entry.shown && !entry.dismissed && entry.pangleAd.isReady
            result.success(ready)
        }
    }

    private fun handleShowAd(call: MethodCall, result: OnceResult) {
        val adHandle = (call.argument<String>("adHandle") ?: "").trim()
        if (adHandle.isEmpty()) {
            result.error("INVALID_ARGS", "adHandle is required", null)
            return
        }
        runOnMain {
            val activity = validActivity()
            if (activity == null) {
                result.error("NO_ACTIVITY", "No active Activity available to show ad", null)
                return@runOnMain
            }
            val entry = adEntries[adHandle]
            if (entry == null || entry.shown || entry.dismissed || !entry.pangleAd.isReady) {
                result.error("AD_NOT_READY", "Ad is not ready for handle: $adHandle", null)
                return@runOnMain
            }

            entry.shown = true
            val showGen = generation.get()
            when (entry) {
                is LoadedAdEntry.AppOpen -> {
                    entry.ad.setAdInteractionCallback(
                        object : PAGAppOpenAdInteractionCallback() {
                            override fun onAdShowed() =
                                emitLifecycleEvent(adHandle, showGen, "showed")

                            override fun onAdClicked() =
                                emitLifecycleEvent(adHandle, showGen, "clicked")

                            override fun onAdDismissed() =
                                handleDismissed(adHandle, showGen)

                            override fun onAdShowFailed(error: PAGErrorModel) =
                                handleShowFailed(adHandle, showGen, error)

                            override fun onAdReturnRevenue(info: PAGAdEcpmInfo?) =
                                emitPaidEvent(adHandle, showGen, info)
                        },
                    )
                    entry.ad.show(activity)
                }

                is LoadedAdEntry.Interstitial -> {
                    entry.ad.setAdInteractionCallback(
                        object : PAGInterstitialAdInteractionCallback() {
                            override fun onAdShowed() =
                                emitLifecycleEvent(adHandle, showGen, "showed")

                            override fun onAdClicked() =
                                emitLifecycleEvent(adHandle, showGen, "clicked")

                            override fun onAdDismissed() =
                                handleDismissed(adHandle, showGen)

                            override fun onAdShowFailed(error: PAGErrorModel) =
                                handleShowFailed(adHandle, showGen, error)

                            override fun onAdReturnRevenue(info: PAGAdEcpmInfo?) =
                                emitPaidEvent(adHandle, showGen, info)
                        },
                    )
                    entry.ad.show(activity)
                }

                is LoadedAdEntry.Rewarded -> {
                    entry.ad.setAdInteractionCallback(
                        object : PAGRewardedAdInteractionCallback() {
                            override fun onAdShowed() =
                                emitLifecycleEvent(adHandle, showGen, "showed")

                            override fun onAdClicked() =
                                emitLifecycleEvent(adHandle, showGen, "clicked")

                            override fun onAdDismissed() =
                                handleDismissed(adHandle, showGen)

                            override fun onAdShowFailed(error: PAGErrorModel) =
                                handleShowFailed(adHandle, showGen, error)

                            override fun onUserEarnedReward(rewardItem: PAGRewardItem?) {
                                emitRewardedEvent(adHandle, showGen, rewardItem)
                            }

                            override fun onUserEarnedRewardFail(error: PAGErrorModel) {
                                emitRewardFailedEvent(adHandle, showGen, error)
                            }

                            override fun onAdReturnRevenue(info: PAGAdEcpmInfo?) =
                                emitPaidEvent(adHandle, showGen, info)
                        },
                    )
                    entry.ad.show(activity)
                }
            }
            result.success(true)
        }
    }

    private fun handleDisposeAd(call: MethodCall, result: OnceResult) {
        val adHandle = (call.argument<String>("adHandle") ?: "").trim()
        runOnMain {
            if (adHandle.isNotEmpty()) {
                loadingTokens.remove(adHandle)
                cleanupHandle(adHandle)
            }
            result.success(true)
        }
    }

    private fun handleDisposeAll(result: OnceResult) {
        runOnMain {
            clearAllState()
            result.success(true)
        }
    }

    private fun handleShowDebugger(result: OnceResult) {
        runOnMain {
            val targetContext: Context? = validActivity() ?: applicationContext
            if (targetContext == null) {
                result.success(
                    mapOf(
                        "supported" to false,
                        "message" to "No Context available for PAGMTestSuite",
                    ),
                )
                return@runOnMain
            }
            try {
                val clazz = Class.forName(TEST_SUITE_CLASS)
                val method = clazz.getMethod("launchTestSuite", Context::class.java)
                method.invoke(null, targetContext)
                result.success(
                    mapOf(
                        "supported" to true,
                        "message" to null,
                    ),
                )
            } catch (_: ClassNotFoundException) {
                result.success(
                    mapOf(
                        "supported" to false,
                        "message" to "PAGMTestSuite not linked",
                    ),
                )
            } catch (_: NoSuchMethodException) {
                result.success(
                    mapOf(
                        "supported" to false,
                        "message" to "PAGMTestSuite not linked",
                    ),
                )
            } catch (_: LinkageError) {
                result.success(
                    mapOf(
                        "supported" to false,
                        "message" to "PAGMTestSuite not linked",
                    ),
                )
            } catch (e: InvocationTargetException) {
                result.success(
                    mapOf(
                        "supported" to false,
                        "message" to (e.targetException?.message ?: e.message ?: "PAGMTestSuite launch failed"),
                    ),
                )
            } catch (e: Exception) {
                result.success(
                    mapOf(
                        "supported" to false,
                        "message" to (e.message ?: "PAGMTestSuite launch failed"),
                    ),
                )
            }
        }
    }

    private fun emitLifecycleEvent(adHandle: String, expectedGen: Long, event: String) {
        sendEventIfActive(
            adHandle = adHandle,
            expectedGen = expectedGen,
            payload = mapOf(
                "adHandle" to adHandle,
                "event" to event,
            ),
        )
    }

    private fun handleDismissed(adHandle: String, expectedGen: Long) {
        runOnMain {
            val entry = adEntries[adHandle]
            if (expectedGen != generation.get() || entry == null || entry.dismissed) {
                return@runOnMain
            }
            entry.dismissed = true
            sendEntryEvent(
                entry = entry,
                payload = mutableMapOf(
                    "adHandle" to adHandle,
                    "event" to "dismissed",
                ),
            )
            scheduleRetentionCleanup(adHandle, expectedGen)
        }
    }

    private fun handleShowFailed(adHandle: String, expectedGen: Long, error: PAGErrorModel?) {
        runOnMain {
            val entry = adEntries[adHandle]
            if (expectedGen != generation.get() || entry == null || entry.dismissed) {
                return@runOnMain
            }
            sendEntryEvent(
                entry = entry,
                payload = mutableMapOf(
                    "adHandle" to adHandle,
                    "event" to "showFailed",
                    "errorCode" to (error?.errorCode?.toString() ?: "SHOW_FAILED"),
                    "errorMessage" to (error?.errorMessage ?: "Failed to show Pangle ad"),
                ),
            )
            cleanupHandle(adHandle)
        }
    }

    private fun emitPaidEvent(adHandle: String, expectedGen: Long, info: PAGAdEcpmInfo?) {
        runOnMain {
            val entry = adEntries[adHandle]
            if (expectedGen != generation.get() || entry == null) {
                return@runOnMain
            }
            sendEntryEvent(
                entry = entry,
                payload = mutableMapOf(
                    "adHandle" to adHandle,
                    "event" to "paid",
                    "network" to normalizeNetwork(info?.adnName),
                    "revenue" to info?.revenue,
                    "currency" to info?.currency,
                ),
            )
        }
    }

    private fun emitRewardedEvent(adHandle: String, expectedGen: Long, rewardItem: PAGRewardItem?) {
        sendEventIfActive(
            adHandle = adHandle,
            expectedGen = expectedGen,
            payload = mapOf(
                "adHandle" to adHandle,
                "event" to "rewarded",
                "rewardAmount" to (rewardItem?.rewardAmount ?: 0),
                "rewardName" to (rewardItem?.rewardName ?: ""),
            ),
        )
    }

    private fun emitRewardFailedEvent(
        adHandle: String,
        expectedGen: Long,
        error: PAGErrorModel?,
    ) {
        sendEventIfActive(
            adHandle = adHandle,
            expectedGen = expectedGen,
            payload = mapOf(
                "adHandle" to adHandle,
                "event" to "rewardFailed",
                "errorCode" to (error?.errorCode?.toString() ?: "REWARD_FAILED"),
                "errorMessage" to (error?.errorMessage ?: "Failed to earn reward"),
            ),
        )
    }

    private fun sendEventIfActive(
        adHandle: String,
        expectedGen: Long,
        payload: Map<String, Any?>,
    ) {
        runOnMain {
            val entry = adEntries[adHandle]
            if (expectedGen != generation.get() || entry == null) {
                return@runOnMain
            }
            sendEntryEvent(entry = entry, payload = payload.toMutableMap())
        }
    }

    private fun sendEntryEvent(
        entry: LoadedAdEntry,
        payload: MutableMap<String, Any?>,
    ) {
        // Prefer the network parsed from this SDK callback. If unavailable,
        // use the network already known for this adHandle.
        val callbackNetwork = (payload["network"] as? String)
            ?.trim()
            ?.takeIf { it.isNotEmpty() }
            ?: normalizeNetwork(entry.pangleAd.winEcpm?.adnName)
            ?: entry.network
        entry.network = callbackNetwork
        payload["network"] = callbackNetwork
        eventSink?.success(payload)
    }

    private fun normalizeNetwork(raw: String?): String? =
        raw?.trim()?.takeIf { it.isNotEmpty() }

    private fun scheduleRetentionCleanup(adHandle: String, expectedGen: Long) {
        retentionRunnables.remove(adHandle)?.let { mainHandler.removeCallbacks(it) }
        val runnable = Runnable {
            if (expectedGen == generation.get()) {
                retentionRunnables.remove(adHandle)
                adEntries.remove(adHandle)
            }
        }
        retentionRunnables[adHandle] = runnable
        mainHandler.postDelayed(runnable, LATE_REVENUE_RETENTION_MS)
    }

    private fun cleanupHandle(adHandle: String) {
        retentionRunnables.remove(adHandle)?.let { mainHandler.removeCallbacks(it) }
        adEntries.remove(adHandle)
    }

    private fun clearAllState() {
        generation.incrementAndGet()
        retentionRunnables.values.forEach { mainHandler.removeCallbacks(it) }
        retentionRunnables.clear()
        adEntries.clear()
        loadingTokens.clear()
    }

    private fun validActivity(): Activity? {
        val candidate = activityRef?.get() ?: return null
        if (candidate.isFinishing || candidate.isDestroyed) return null
        return candidate
    }

    private fun runOnMain(block: () -> Unit) {
        if (Looper.myLooper() == Looper.getMainLooper()) {
            block()
        } else {
            mainHandler.post(block)
        }
    }

    private class OnceResult(
        private val delegate: Result,
        private val mainHandler: Handler,
    ) {
        private val replied = AtomicBoolean(false)

        fun success(value: Any?) {
            if (!replied.compareAndSet(false, true)) return
            dispatch { delegate.success(value) }
        }

        fun error(code: String, message: String?, details: Any?) {
            if (!replied.compareAndSet(false, true)) return
            dispatch { delegate.error(code, message, details) }
        }

        fun notImplemented() {
            if (!replied.compareAndSet(false, true)) return
            dispatch { delegate.notImplemented() }
        }

        private fun dispatch(action: () -> Unit) {
            if (Looper.myLooper() == Looper.getMainLooper()) {
                action()
            } else {
                mainHandler.post(action)
            }
        }
    }
}
