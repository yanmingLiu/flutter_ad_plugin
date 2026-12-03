part of '../flutter_ad_cloudx.dart';

/// A loaded CloudX fullscreen ad exposed to the core as an opaque object.
class CloudXAdHandle {
  CloudXAdHandle({
    required this.adHandle,
    required this.type,
    required this.adUnitId,
    String? loadedNetwork,
    double? estimatedRevenue,
  }) : _loadedNetwork = loadedNetwork,
       _estimatedRevenue = estimatedRevenue;

  /// Internal handle id used only for routing and diagnostics.
  final String adHandle;

  final AdType type;
  final String adUnitId;

  String? _loadedNetwork;
  double? _estimatedRevenue;

  /// Winning network reported when the ad loaded.
  String? get loadedNetwork => _loadedNetwork;

  /// Estimated revenue in micros reported when the ad loaded.
  double? get estimatedRevenue => _estimatedRevenue;

  String? _latestNetwork;

  /// Business placement passed to the CloudX show call.
  String? showPlacement;

  void Function(AdRawCallback callback)? onCallback;
  void Function()? onAdShowed;
  void Function()? onClosed;

  void Function()? _onDismissedComplete;
  void Function(int? code, String? message)? _onShowFailedComplete;

  Timer? _displayWatchdog;
  Timer? _retentionTimer;

  bool showed = false;
  bool dismissed = false;
  bool showFailed = false;
  bool paid = false;
  bool rewarded = false;
  bool disposed = false;
  bool nativeDestroyed = false;

  String? _effectiveNetwork(Object? eventNetwork) {
    final trimmed = _normalizedString(eventNetwork);
    if (trimmed != null) {
      _latestNetwork = trimmed;
    }
    return _latestNetwork ?? _loadedNetwork;
  }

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

  void emitShowed(CloudXAd ad) {
    if (disposed || dismissed || showFailed || showed) return;
    showed = true;
    _displayWatchdog?.cancel();
    _displayWatchdog = null;
    onAdShowed?.call();
    onCallback?.call(AdShowedCallback(this, _effectiveNetwork(ad.networkName)));
  }

  void emitClicked(CloudXAd ad) {
    if (disposed || dismissed || showFailed) return;
    onCallback?.call(
      AdClickedCallback(this, _effectiveNetwork(ad.networkName)),
    );
  }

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

  void emitRewarded(CloudXAd ad, CloudXReward reward) {
    if (disposed || dismissed || showFailed || rewarded) return;
    rewarded = true;
    onCallback?.call(
      AdRewardedCallback(
        this,
        reward.amount,
        _normalizedString(reward.label),
        _effectiveNetwork(ad.networkName),
      ),
    );
  }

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

  /// Completes a pending show with a failure without emitting an event.
  void abortShow(String reason) {
    _displayWatchdog?.cancel();
    _displayWatchdog = null;
    final complete = _onShowFailedComplete;
    _onDismissedComplete = null;
    _onShowFailedComplete = null;
    complete?.call(null, reason);
  }

  void updateFromReload(CloudXAd ad) {
    if (disposed) return;
    _loadedNetwork = _normalizedString(ad.networkName) ?? _loadedNetwork;
    _estimatedRevenue =
        parseCloudXRevenueMicros(ad.revenue) ?? _estimatedRevenue;
  }

  void startRetention(Duration duration, void Function() onExpire) {
    _retentionTimer?.cancel();
    _retentionTimer = Timer(duration, onExpire);
  }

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

class _CloudXPendingLoad {
  _CloudXPendingLoad({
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

/// Tracks the native resources and request state for one SDK ad unit.
class _CloudXUnitState {
  _CloudXPendingLoad? pending;
  CloudXAdHandle? active;
  AdType? nativeType;

  bool get isOccupied => pending != null || active != null;
}

/// Routes CloudX's process-global callbacks by ad unit and owns handles.
class _CloudXEventHub {
  _CloudXEventHub({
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

  // CloudX load callbacks only identify the SDK unit.
  final _units = <String, _CloudXUnitState>{};
  final _retainedByPlacement = <String, CloudXAdHandle>{};

  static int _handleSequence = 0;
  bool _installed = false;
  bool _disposed = false;

  void install() {
    if (_installed || _disposed) return;
    _installed = true;
    _gateway.setInterstitialListener(interstitialListener);
    _gateway.setRewardedListener(rewardedListener);
    _logger.v('✅ [cloudx] global listeners installed');
  }

  String nextHandleId(AdType type) =>
      'cloudx_${type.name}_${++_handleSequence}';

  bool canStartLoad(String unitId) =>
      !_disposed && !(_units[unitId]?.isOccupied ?? false);

  void registerPending(_CloudXPendingLoad pending) {
    if (_disposed) return;
    final state = _units.putIfAbsent(pending.unitId, _CloudXUnitState.new);
    state.nativeType = pending.type;
    state.pending = pending;
  }

  void loadSdk(AdType type, String unitId) {
    if (type == AdType.interstitial) {
      _gateway.loadInterstitial(adUnitId: unitId);
    } else if (type == AdType.rewarded) {
      _gateway.loadRewarded(adUnitId: unitId);
    } else {
      throw UnsupportedError('CloudX does not support type=$type');
    }
  }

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

  bool ownsActiveHandle(CloudXAdHandle handle) =>
      !_disposed &&
      !handle.disposed &&
      identical(_units[handle.adUnitId]?.active, handle);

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

  void abortPending(String unitId, String handleId) {
    final state = _units[unitId];
    if (state == null || state.pending?.handleId != handleId) return;
    state.pending = null;
    _destroyUnit(unitId, force: true);
  }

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

  // --- CloudX listener callbacks ---

  void _onLoaded(AdType type, CloudXAd ad) {
    final unitId = _normalizedString(ad.adUnitId);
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
      loadedNetwork: _normalizedString(ad.networkName),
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
    final placement = _normalizedString(ad.placement);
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
    // CloudX docs: the shown ad still counts as showing, so destroy before the
    // core's onClosed callback starts the next load.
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

  // --- Handle bookkeeping ---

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
    final eventPlacement = _normalizedString(ad.placement);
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
