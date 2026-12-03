import 'dart:async';

import 'package:cloudx_flutter/cloudx.dart';
import 'package:flutter_ad_core/flutter_ad_core.dart';

import 'configuration.dart';
import 'gateway.dart';

/// 暴露给核心编排引擎持有的 CloudX 已加载全屏广告句柄。
class CloudXAdHandle {
  /// 创建 CloudX 广告句柄。
  CloudXAdHandle({
    required this.adHandle,
    required this.type,
    required this.adUnitId,
    String? loadedNetwork,
    double? estimatedRevenue,
  }) : _loadedNetwork = loadedNetwork,
       _estimatedRevenue = estimatedRevenue;

  /// 仅供事件路由与诊断日志使用的内部句柄 ID。
  final String adHandle;

  /// 广告形式。
  final AdType type;

  /// CloudX 广告单元 ID。
  final String adUnitId;

  String? _loadedNetwork;
  double? _estimatedRevenue;

  /// 加载完成时上报的填充三方网络名称。
  String? get loadedNetwork => _loadedNetwork;

  /// 加载完成时上报的预估收益（micros）。
  double? get estimatedRevenue => _estimatedRevenue;

  String? _latestNetwork;

  /// 透传给 CloudX 展示接口的唯一追踪广告位标签。
  String? showPlacement;

  /// 核心引擎注入的原始回调接收器。
  void Function(AdRawCallback callback)? onCallback;

  /// 展示开始回调。
  void Function()? onAdShowed;

  /// 关闭回调。
  void Function()? onClosed;

  void Function()? _onDismissedComplete;
  void Function(int? code, String? message)? _onShowFailedComplete;

  Timer? _displayWatchdog;
  Timer? _retentionTimer;

  /// 是否已开始展示。
  bool showed = false;

  /// 是否已关闭。
  bool dismissed = false;

  /// 是否已发生展示失败。
  bool showFailed = false;

  /// 是否已上报展示收益。
  bool paid = false;

  /// 是否已发放激励奖励。
  bool rewarded = false;

  /// 是否已销毁。
  bool disposed = false;

  /// 原生广告单元是否已完成销毁清理。
  bool nativeDestroyed = false;

  String? _effectiveNetwork(Object? eventNetwork) {
    final trimmed = cloudXNormalizedString(eventNetwork);
    if (trimmed != null) {
      _latestNetwork = trimmed;
    }
    return _latestNetwork ?? _loadedNetwork;
  }

  /// 绑定展示生命周期完成回调并启动展示超时看门狗。
  void attachShow({
    required void Function(AdRawCallback callback)? onCallback,
    required void Function()? onAdShowed,
    required void Function()? onClosed,
    required void Function() onDismissedComplete,
    required void Function(int? code, String? message) onShowFailedComplete,
    required Duration watchdog,
    required void Function() onWatchdog,
  }) {
    this.onCallback = onCallback;
    this.onAdShowed = onAdShowed;
    this.onClosed = onClosed;
    _onDismissedComplete = onDismissedComplete;
    _onShowFailedComplete = onShowFailedComplete;
    _displayWatchdog?.cancel();
    _displayWatchdog = Timer(watchdog, onWatchdog);
  }

  /// 派发展示成功事件并取消展示启动看门狗。
  void emitShowed(CloudXAd ad) {
    if (disposed || dismissed || showFailed || showed) return;
    showed = true;
    _displayWatchdog?.cancel();
    _displayWatchdog = null;
    onAdShowed?.call();
    onCallback?.call(AdShowedCallback(this, _effectiveNetwork(ad.networkName)));
  }

  /// 派发点击事件。
  void emitClicked(CloudXAd ad) {
    if (disposed || dismissed || showFailed) return;
    onCallback?.call(
      AdClickedCallback(this, _effectiveNetwork(ad.networkName)),
    );
  }

  /// 派发收益事件。
  void emitPaid(CloudXAd ad) {
    if (disposed || showFailed || paid) return;
    final valueMicros = parseCloudXRevenueMicros(ad.revenue);
    if (valueMicros == null) return;
    paid = true;
    onCallback?.call(
      AdPaidCallback(
        this,
        valueMicros,
        'USD',
        _effectiveNetwork(ad.networkName),
        estimatedRevenue: _estimatedRevenue,
      ),
    );
  }

  /// 派发激励奖励事件。
  void emitRewarded(CloudXAd ad, CloudXReward reward) {
    if (disposed || dismissed || showFailed || rewarded) return;
    rewarded = true;
    onCallback?.call(
      AdRewardedCallback(
        this,
        reward.amount,
        cloudXNormalizedString(reward.label),
        _effectiveNetwork(ad.networkName),
      ),
    );
  }

  /// 派发广告关闭事件并结算 `show()` Future。
  void emitDismissed(CloudXAd? ad) {
    if (disposed || dismissed || showFailed) return;
    dismissed = true;
    _displayWatchdog?.cancel();
    _displayWatchdog = null;
    final network = _effectiveNetwork(ad?.networkName);
    onClosed?.call();
    onCallback?.call(AdClosedCallback(this, network));
    final complete = _onDismissedComplete;
    _onDismissedComplete = null;
    _onShowFailedComplete = null;
    complete?.call();
  }

  /// 派发展示失败事件并结算 `show()` Future。
  void emitShowFailed({int? errorCode, String? errorMessage, CloudXAd? ad}) {
    if (disposed || showFailed || dismissed) return;
    showFailed = true;
    _displayWatchdog?.cancel();
    _displayWatchdog = null;
    onCallback?.call(
      AdShowFailedCallback(
        this,
        errorCode,
        errorMessage,
        _effectiveNetwork(ad?.networkName),
      ),
    );
    final complete = _onShowFailedComplete;
    _onDismissedComplete = null;
    _onShowFailedComplete = null;
    complete?.call(errorCode, errorMessage);
  }

  /// 不派发失败埋点事件，仅强制终止挂起的展示 Future。
  void abortShow(String reason) {
    _displayWatchdog?.cancel();
    _displayWatchdog = null;
    final complete = _onShowFailedComplete;
    _onDismissedComplete = null;
    _onShowFailedComplete = null;
    complete?.call(null, reason);
  }

  /// 在 SDK 自动重载过期广告时同步更新句柄的网络与预估收益元数据。
  void updateFromReload(CloudXAd ad) {
    if (disposed) return;
    _loadedNetwork = cloudXNormalizedString(ad.networkName) ?? _loadedNetwork;
    _estimatedRevenue =
        parseCloudXRevenueMicros(ad.revenue) ?? _estimatedRevenue;
  }

  /// 启动关闭后的迟到收益保留定时器。
  void startRetention(Duration duration, void Function() onExpire) {
    _retentionTimer?.cancel();
    _retentionTimer = Timer(duration, onExpire);
  }

  /// 清理计时器与回调引用并标记销毁。
  void disposeContext() {
    disposed = true;
    _displayWatchdog?.cancel();
    _displayWatchdog = null;
    _retentionTimer?.cancel();
    _retentionTimer = null;
    onCallback = null;
    onAdShowed = null;
    onClosed = null;
    _onDismissedComplete = null;
    _onShowFailedComplete = null;
  }
}

/// 在途加载请求上下文（包内使用）。
class CloudXPendingLoad {
  /// 创建在途加载请求上下文。
  CloudXPendingLoad({
    required this.handleId,
    required this.type,
    required this.unitId,
    required this.onCallback,
    required this.onLoaded,
    required this.onFailed,
  });

  final String handleId;
  final AdType type;
  final String unitId;
  final void Function(AdRawCallback callback)? onCallback;
  final void Function(CloudXAdHandle handle) onLoaded;
  final void Function(Object error) onFailed;
}

class _CloudXUnitState {
  CloudXPendingLoad? pending;
  CloudXAdHandle? active;
  AdType? nativeType;

  bool get isOccupied => pending != null || active != null;
}

/// 托管 CloudX 全局监听并将事件按广告单元及追踪 `placement` 路由到对应句柄（包内使用）。
class CloudXEventHub {
  /// 创建 CloudX 事件中心。
  CloudXEventHub({
    required CloudXGateway gateway,
    this.lateRevenueRetention = const Duration(seconds: 30),
    this.displayWatchdog = const Duration(seconds: 10),
    AppLogger? logger,
  }) : _gateway = gateway,
       _logger = logger ?? log {
    interstitialListener = CloudXInterstitialListener(
      onAdLoaded: (ad) => _onLoaded(AdType.interstitial, ad),
      onAdLoadFailed: (unitId, error) =>
          _onLoadFailed(AdType.interstitial, unitId, error),
      onAdDisplayed: (ad) => _onDisplayed(AdType.interstitial, ad),
      onAdDisplayFailed: (ad, error) =>
          _onDisplayFailed(AdType.interstitial, ad, error),
      onAdClicked: (ad) => _onClicked(AdType.interstitial, ad),
      onAdHidden: (ad) => _onHidden(AdType.interstitial, ad),
      onAdRevenuePaid: (ad) => _onPaid(AdType.interstitial, ad),
      onExpiredAdReloaded: (_, replacement) =>
          _onExpiredReloaded(AdType.interstitial, replacement),
    );
    rewardedListener = CloudXRewardedListener(
      onAdLoaded: (ad) => _onLoaded(AdType.rewarded, ad),
      onAdLoadFailed: (unitId, error) =>
          _onLoadFailed(AdType.rewarded, unitId, error),
      onAdDisplayed: (ad) => _onDisplayed(AdType.rewarded, ad),
      onAdDisplayFailed: (ad, error) =>
          _onDisplayFailed(AdType.rewarded, ad, error),
      onAdClicked: (ad) => _onClicked(AdType.rewarded, ad),
      onAdHidden: (ad) => _onHidden(AdType.rewarded, ad),
      onAdReceivedReward: (ad, reward) => _onRewarded(ad, reward),
      onAdRevenuePaid: (ad) => _onPaid(AdType.rewarded, ad),
      onExpiredAdReloaded: (_, replacement) =>
          _onExpiredReloaded(AdType.rewarded, replacement),
    );
  }

  final CloudXGateway _gateway;
  final Duration lateRevenueRetention;
  final Duration displayWatchdog;
  final AppLogger _logger;

  late final CloudXInterstitialListener interstitialListener;
  late final CloudXRewardedListener rewardedListener;

  // CloudX 加载回调仅识别 adUnitId，因此同一单元同一时刻只允许一个在途或未消费请求。
  final _units = <String, _CloudXUnitState>{};
  final _retainedByPlacement = <String, CloudXAdHandle>{};

  static int _handleSequence = 0;
  bool _installed = false;
  bool _disposed = false;

  /// 是否已销毁。
  bool get isDisposed => _disposed;

  /// 注册 CloudX 全局监听（幂等）。
  void install() {
    if (_installed || _disposed) return;
    _installed = true;
    _gateway.setInterstitialListener(interstitialListener);
    _gateway.setRewardedListener(rewardedListener);
    _logger.v('✅ [cloudx] global listeners installed');
  }

  /// 生成递增的唯一句柄 ID。
  String nextHandleId(AdType type) =>
      'cloudx_${type.name}_${++_handleSequence}';

  /// 判断指定单元当前是否空闲、可发起新加载。
  bool canStartLoad(String unitId) =>
      !_disposed && !(_units[unitId]?.isOccupied ?? false);

  /// 登记在途加载请求。
  void registerPending(CloudXPendingLoad pending) {
    if (_disposed) return;
    final state = _units.putIfAbsent(pending.unitId, _CloudXUnitState.new);
    state.nativeType = pending.type;
    state.pending = pending;
  }

  /// 调用原生 SDK 发起加载。
  void loadSdk(AdType type, String unitId) {
    if (type == AdType.interstitial) {
      _gateway.loadInterstitial(adUnitId: unitId);
    } else if (type == AdType.rewarded) {
      _gateway.loadRewarded(adUnitId: unitId);
    } else {
      throw UnsupportedError('CloudX does not support type=$type');
    }
  }

  /// 调用原生 SDK 展示广告并携带追踪标识 [placement]。
  void showSdk(CloudXAdHandle handle, String placement) {
    if (handle.type == AdType.interstitial) {
      _gateway.showInterstitial(
        adUnitId: handle.adUnitId,
        placement: placement,
      );
    } else if (handle.type == AdType.rewarded) {
      _gateway.showRewarded(adUnitId: handle.adUnitId, placement: placement);
    }
  }

  /// 判断当前单元的活跃归属句柄是否为 [handle]。
  bool ownsActiveHandle(CloudXAdHandle handle) =>
      !_disposed &&
      !handle.disposed &&
      identical(_units[handle.adUnitId]?.active, handle);

  /// 查询句柄对应的原生广告是否就绪（带 2s 超时保护）。
  Future<bool> isReady(CloudXAdHandle handle) async {
    if (!ownsActiveHandle(handle)) return false;
    try {
      final future = handle.type == AdType.interstitial
          ? _gateway.isInterstitialReady(adUnitId: handle.adUnitId)
          : _gateway.isRewardedReady(adUnitId: handle.adUnitId);
      return await future.timeout(const Duration(seconds: 2));
    } catch (_) {
      return false;
    }
  }

  /// 终止并清理尚未返回的在途加载请求。
  void abortPending(String unitId, String handleId) {
    final state = _units[unitId];
    if (state == null || state.pending?.handleId != handleId) return;
    state.pending = null;
    _destroyUnit(unitId, force: true);
  }

  /// 释放句柄上下文并清理对应的原生单元实例。
  void releaseHandle(CloudXAdHandle handle) {
    if (handle.disposed) return;
    final placement = handle.showPlacement;
    if (identical(_retainedByPlacement[placement], handle)) {
      _retainedByPlacement.remove(placement);
    }
    handle.abortShow('CloudX handle disposed');
    handle.disposeContext();
    final unit = handle.adUnitId;
    final state = _units[unit];
    if (state != null && identical(state.active, handle)) {
      state.active = null;
    }
    if (!handle.nativeDestroyed) {
      handle.nativeDestroyed = true;
      _destroyUnit(unit);
    }
  }

  /// 在确认原生界面已关闭但未收到隐藏回调时，主动结算当前正在展示的句柄。
  bool recoverDismissedShow() {
    for (final handle
        in _units.values.map((state) => state.active).nonNulls.toList()) {
      final placement = handle.showPlacement;
      if (!handle.showed || placement == null) continue;
      _finishDismissal(handle, null);
      return true;
    }
    return false;
  }

  void _onLoaded(AdType type, CloudXAd ad) {
    final unitId = cloudXNormalizedString(ad.adUnitId);
    if (unitId == null) return;
    final state = _units[unitId];
    if (_disposed || state == null) return;
    final pending = state.pending;
    if (pending == null || pending.type != type) return;

    state.pending = null;
    final handle = CloudXAdHandle(
      adHandle: pending.handleId,
      type: type,
      adUnitId: unitId,
      loadedNetwork: cloudXNormalizedString(ad.networkName),
      estimatedRevenue: parseCloudXRevenueMicros(ad.revenue),
    )..onCallback = pending.onCallback;

    state.active = handle;
    pending.onLoaded(handle);
  }

  void _onLoadFailed(AdType type, String unitId, CloudXError error) {
    final state = _units[unitId];
    if (state == null) return;
    final pending = state.pending;
    if (pending == null || pending.type != type) return;
    state.pending = null;
    _destroyUnit(unitId);
    pending.onFailed(
      CloudXAdError(error.message, code: error.code, codeName: error.codeName),
    );
  }

  void _onDisplayed(AdType type, CloudXAd ad) {
    _activeFor(type, ad)?.emitShowed(ad);
  }

  void _onClicked(AdType type, CloudXAd ad) {
    _activeFor(type, ad)?.emitClicked(ad);
  }

  void _onPaid(AdType type, CloudXAd ad) {
    final placement = cloudXNormalizedString(ad.placement);
    if (placement != null) {
      final retained = _retainedByPlacement[placement];
      if (retained != null &&
          retained.adUnitId == ad.adUnitId &&
          retained.type == type) {
        retained.emitPaid(ad);
        return;
      }
    }
    _activeFor(
      type,
      ad,
      allowMissingPlacement: !_hasUnpaidRetainedForUnit(type, ad.adUnitId),
    )?.emitPaid(ad);
  }

  void _onRewarded(CloudXAd ad, CloudXReward reward) {
    _activeFor(AdType.rewarded, ad)?.emitRewarded(ad, reward);
  }

  void _onHidden(AdType type, CloudXAd ad) {
    final handle = _activeFor(type, ad);
    if (handle == null) return;
    _finishDismissal(handle, ad);
  }

  void _finishDismissal(CloudXAdHandle handle, CloudXAd? ad) {
    // 根据 CloudX 文档，在通知业务触发下一轮加载之前先释放当前原生单元占用。
    if (!handle.nativeDestroyed) {
      handle.nativeDestroyed = true;
      _destroyUnit(handle.adUnitId, force: true);
    }

    _units[handle.adUnitId]?.active = null;
    final placement = handle.showPlacement!;
    _retainedByPlacement[placement] = handle;
    handle.startRetention(lateRevenueRetention, () {
      _retainedByPlacement.remove(placement);
      handle.disposeContext();
    });
    handle.emitDismissed(ad);
  }

  void _onDisplayFailed(AdType type, CloudXAd ad, CloudXError error) {
    final handle = _activeFor(type, ad);
    if (handle == null) return;
    failShow(handle, errorCode: error.code, message: error.message, ad: ad);
  }

  /// 触发句柄展示失败并释放其所有资源。
  void failShow(
    CloudXAdHandle handle, {
    int? errorCode,
    required String? message,
    CloudXAd? ad,
  }) {
    handle.emitShowFailed(errorCode: errorCode, errorMessage: message, ad: ad);
    if (handle.showFailed) releaseHandle(handle);
  }

  void _onExpiredReloaded(AdType type, CloudXAd replacement) {
    final handle = _units[replacement.adUnitId]?.active;
    if (handle == null ||
        handle.disposed ||
        handle.type != type ||
        handle.dismissed) {
      return;
    }
    handle.updateFromReload(replacement);
    _logger.v(
      '♻️ [cloudx] expired ad reloaded: unit=${replacement.adUnitId} '
      'network=${replacement.networkName}',
    );
  }

  bool _hasUnpaidRetainedForUnit(AdType type, String adUnitId) {
    return _retainedByPlacement.values.any(
      (handle) =>
          !handle.disposed &&
          !handle.paid &&
          handle.type == type &&
          handle.adUnitId == adUnitId,
    );
  }

  CloudXAdHandle? _activeFor(
    AdType type,
    CloudXAd ad, {
    bool allowMissingPlacement = true,
  }) {
    final state = _units[ad.adUnitId];
    final handle = state?.active;
    if (handle == null || handle.disposed || handle.type != type) return null;
    final eventPlacement = cloudXNormalizedString(ad.placement);
    final expected = handle.showPlacement;
    if (expected == null) return null;
    if (eventPlacement == expected) return handle;
    if (eventPlacement == null && allowMissingPlacement) {
      return handle;
    }
    _logger.v(
      '⚠️ [cloudx] ignored unmatched show callback: unit=${ad.adUnitId}',
    );
    return null;
  }

  void _destroyUnit(String unitId, {bool force = false}) {
    final state = _units[unitId];
    if (state == null || (!force && state.isOccupied)) return;
    final type = state.nativeType;
    state.nativeType = null;
    if (!state.isOccupied) _units.remove(unitId);
    if (type == null) return;
    try {
      if (type == AdType.interstitial) {
        _gateway.destroyInterstitial(adUnitId: unitId);
      } else if (type == AdType.rewarded) {
        _gateway.destroyRewarded(adUnitId: unitId);
      }
    } catch (error) {
      _logger.v('⚠️ [cloudx] destroy failed: unit=$unitId error=$error');
    }
  }

  /// 解绑监听并终止所有待加载请求与展示中句柄。
  void dispose() {
    if (_disposed) return;
    _disposed = true;
    _gateway.setInterstitialListener(null);
    _gateway.setRewardedListener(null);

    for (final state in _units.values.toList()) {
      final pending = state.pending;
      state.pending = null;
      pending?.onFailed(StateError('CloudXPlatform has been disposed'));
      final handle = state.active;
      state.active = null;
      handle?.abortShow('CloudXPlatform has been disposed');
      handle?.disposeContext();
    }
    for (final handle in _retainedByPlacement.values) {
      handle.abortShow('CloudXPlatform has been disposed');
      handle.disposeContext();
    }
    _retainedByPlacement.clear();

    for (final unitId in _units.keys.toList()) {
      _destroyUnit(unitId, force: true);
    }
    _units.clear();
    _logger.v('🧹 [cloudx] global listeners disposed');
  }
}
