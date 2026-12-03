part of '../flutter_ad_max.dart';

/// Callback type used by MAX handles to emit SDK-agnostic lifecycle events.
typedef MaxAdCallback = void Function(AdRawCallback callback);

/// Common fullscreen placement options read from [AdUnitConfig.options].
class MaxFullscreenOptions {
  const MaxFullscreenOptions({this.placement, this.customData});

  final String? placement;
  final String? customData;

  factory MaxFullscreenOptions.fromUnit(AdUnitConfig unit) {
    return MaxFullscreenOptions(
      placement: maxStringOption(unit.options, 'placement'),
      customData: maxStringOption(unit.options, 'custom_data'),
    );
  }
}

/// Common inline placement options read from [AdUnitConfig.options].
class MaxInlineOptions {
  const MaxInlineOptions({
    required this.adFormat,
    this.placement,
    this.customData,
    this.extraParameters,
    this.localExtraParameters,
    this.isAdaptive = true,
    this.autoRefresh = true,
    this.width,
    this.height,
  });

  final AdFormat adFormat;
  final String? placement;
  final String? customData;
  final Map<String, String?>? extraParameters;
  final Map<String, dynamic>? localExtraParameters;
  final bool isAdaptive;
  final bool autoRefresh;
  final double? width;
  final double? height;

  factory MaxInlineOptions.fromUnit(AdUnitConfig unit) {
    final rawFormat = maxStringOption(unit.options, 'ad_format');
    return MaxInlineOptions(
      adFormat: rawFormat?.toLowerCase() == AdFormat.mrec.value
          ? AdFormat.mrec
          : AdFormat.banner,
      placement: maxStringOption(unit.options, 'placement'),
      customData: maxStringOption(unit.options, 'custom_data'),
      extraParameters: _stringMapOption(unit.options, 'extra_parameters'),
      localExtraParameters: _dynamicMapOption(
        unit.options,
        'local_extra_parameters',
      ),
      isAdaptive: maxBoolOption(
        unit.options,
        'is_adaptive',
        defaultValue: true,
      ),
      autoRefresh: maxBoolOption(
        unit.options,
        'auto_refresh',
        defaultValue: true,
      ),
      width: maxDoubleOption(unit.options, 'width'),
      height: maxDoubleOption(unit.options, 'height'),
    );
  }
}

/// Handle returned by a MAX fullscreen load.
///
/// MAX fullscreen events are addressed by `adUnitId`, not by a request id.
/// This handle is the stable object cached by the core and later passed back to
/// the fullscreen adapter's `show` method. The platform event hub uses it to
/// bind SDK callbacks to the request that produced it.
class MaxFullscreenHandle {
  MaxFullscreenHandle({
    required this.type,
    required this.adUnitId,
    required this.placement,
    required this.customData,
  });

  final AdType type;
  final String adUnitId;
  final String? placement;
  final String? customData;

  double? estimatedRevenue;
  MaxAd? lastAd;
  MaxAdCallback? onCallback;
  void Function(MaxAd ad)? onLoaded;
  void Function(MaxError error)? onLoadFailed;
  void Function(MaxAd ad)? onDisplayed;
  VoidCallback? _recoverDismissedShow;
  VoidCallback? _onShowDisposed;
  bool _awaitingShowTermination = false;
  void Function(MaxAd ad, MaxError error)? onDisplayFailed;
  void Function(MaxAd ad)? onHidden;
  void Function(MaxReward reward)? onRewarded;
  bool ready = false;
  bool loadFailed = false;
  bool disposed = false;

  void emitLoaded(MaxAd ad) {
    if (disposed || ready) return;
    loadFailed = false;
    lastAd = ad;
    estimatedRevenue = _maxRevenueMicros(ad.revenue);
    ready = true;
    onLoaded?.call(ad);
  }

  void emitLoadFailed(MaxError error) {
    if (disposed || loadFailed) return;
    loadFailed = true;
    ready = false;
    onLoadFailed?.call(error);
  }

  void emitDisplayed(MaxAd ad) {
    if (disposed) return;
    lastAd = ad;
    onDisplayed?.call(ad);
  }

  void emitDisplayFailed(MaxAd ad, MaxError error) {
    if (disposed) return;
    ready = false;
    lastAd = ad;
    onDisplayFailed?.call(ad, error);
  }

  void emitHidden(MaxAd ad) {
    if (disposed) return;
    ready = false;
    lastAd = ad;
    onHidden?.call(ad);
  }

  void emitRewarded(MaxReward reward) {
    if (disposed) return;
    onRewarded?.call(reward);
  }

  void emitPaid(MaxAd ad) {
    if (disposed) return;
    lastAd = ad;
    final revenueMicros = _maxRevenueMicros(ad.revenue);
    if (revenueMicros == null) return;
    onCallback?.call(
      AdPaidCallback(
        this,
        revenueMicros,
        'USD',
        ad.networkName,
        estimatedRevenue: estimatedRevenue,
      ),
    );
  }

  void emitClicked(MaxAd ad) {
    if (disposed) return;
    lastAd = ad;
    onCallback?.call(AdClickedCallback(this, ad.networkName));
  }

  void dispose() {
    if (disposed) return;
    disposed = true;
    final onShowDisposed = _onShowDisposed;
    _onShowDisposed = null;
    ready = false;
    loadFailed = false;
    lastAd = null;
    onCallback = null;
    onLoaded = null;
    onLoadFailed = null;
    onDisplayed = null;
    _recoverDismissedShow = null;
    _awaitingShowTermination = false;
    onDisplayFailed = null;
    onHidden = null;
    onRewarded = null;
    onShowDisposed?.call();
  }
}

/// Handle returned by a MAX banner prepare call.
class MaxBannerHandle {
  MaxBannerHandle({
    required this.adUnitId,
    required this.adFormat,
    required this.isAdaptive,
    required this.autoRefresh,
    required this.placement,
    required this.customData,
    required this.extraParameters,
    required this.localExtraParameters,
    required this.width,
    required this.height,
  });

  final String adUnitId;
  final AdFormat adFormat;
  final bool isAdaptive;
  final bool autoRefresh;
  final String? placement;
  final String? customData;
  final Map<String, String?>? extraParameters;
  final Map<String, dynamic>? localExtraParameters;
  final double? width;
  final double? height;

  final _earlyCallbacks = <AdViewId, void Function()>{};
  AdViewId? adViewId;
  double? estimatedRevenue;
  MaxAd? lastAd;
  MaxAdCallback? onCallback;
  void Function(MaxAd ad)? onLoaded;
  void Function(MaxError error)? onLoadFailed;
  bool loaded = false;
  bool failed = false;
  bool disposed = false;

  void emitLoaded(MaxAd ad) {
    if (disposed || loaded) return;
    loaded = true;
    failed = false;
    lastAd = ad;
    estimatedRevenue = _maxRevenueMicros(ad.revenue);
    onLoaded?.call(ad);
  }

  void emitLoadFailed(MaxError error) {
    if (disposed || loaded || failed) return;
    failed = true;
    onLoadFailed?.call(error);
  }

  void emitPaid(MaxAd ad) {
    if (disposed) return;
    lastAd = ad;
    final revenueMicros = _maxRevenueMicros(ad.revenue);
    if (revenueMicros == null) return;
    onCallback?.call(
      AdPaidCallback(
        this,
        revenueMicros,
        'USD',
        ad.networkName,
        estimatedRevenue: estimatedRevenue,
      ),
    );
  }

  void emitClicked(MaxAd ad) {
    if (disposed) return;
    lastAd = ad;
    onCallback?.call(AdClickedCallback(this, ad.networkName));
  }

  void dispose() {
    if (disposed) return;
    disposed = true;
    _earlyCallbacks.clear();
    final adViewId = this.adViewId;
    if (adViewId != null) {
      unawaited(AppLovinMAX.destroyWidgetAdView(adViewId));
    }
    loaded = false;
    failed = false;
    lastAd = null;
    onCallback = null;
    onLoaded = null;
    onLoadFailed = null;
  }
}

/// Handle returned by a MAX native prepare call.
///
/// MAX has no headless native load API. The actual request starts when
/// [MaxNativeView] attaches the [MaxNativeAdViewController] to the widget tree.
/// Consequently loading is reported through callbacks after the core already
/// accepted this handle. This is an explicit platform capability limitation:
/// MAX native ads cannot complete the core's `prepare -> loaded` contract
/// before widget attachment.
class MaxNativeHandle {
  MaxNativeHandle({
    required this.adUnitId,
    required this.controller,
    required this.placement,
    required this.customData,
    required this.extraParameters,
    required this.localExtraParameters,
  });

  final String adUnitId;
  final MaxNativeAdViewController controller;
  final String? placement;
  final String? customData;
  final Map<String, String?>? extraParameters;
  final Map<String, dynamic>? localExtraParameters;

  MaxAdCallback? onCallback;
  void Function(MaxAd ad)? onLoaded;
  void Function(MaxError error)? onLoadFailed;
  double? estimatedRevenue;
  MaxAd? lastAd;
  bool loaded = false;
  bool failed = false;
  bool disposed = false;

  void emitLoaded(MaxAd ad) {
    if (disposed || loaded) return;
    failed = false;
    loaded = true;
    lastAd = ad;
    estimatedRevenue = _maxRevenueMicros(ad.revenue);
    onLoaded?.call(ad);
  }

  void emitLoadFailed(MaxError error) {
    if (disposed || failed) return;
    failed = true;
    loaded = false;
    onLoadFailed?.call(error);
  }

  void emitPaid(MaxAd ad) {
    if (disposed) return;
    lastAd = ad;
    final revenueMicros = _maxRevenueMicros(ad.revenue);
    if (revenueMicros == null) return;
    onCallback?.call(
      AdPaidCallback(
        this,
        revenueMicros,
        'USD',
        ad.networkName,
        estimatedRevenue: estimatedRevenue,
      ),
    );
  }

  void emitClicked(MaxAd ad) {
    if (disposed) return;
    lastAd = ad;
    onCallback?.call(AdClickedCallback(this, ad.networkName));
  }

  void dispose() {
    if (disposed) return;
    disposed = true;
    loaded = false;
    failed = false;
    lastAd = null;
    onCallback = null;
    onLoaded = null;
    onLoadFailed = null;
    controller.dispose();
  }
}

double? _maxRevenueMicros(double revenue) {
  if (!revenue.isFinite || revenue < 0) return null;
  return revenue * 1000000;
}

String? maxStringOption(Map<String, Object?> options, String key) {
  final value = options[key];
  if (value is String && value.trim().isNotEmpty) {
    return value.trim();
  }
  return null;
}

bool maxBoolOption(
  Map<String, Object?> options,
  String key, {
  required bool defaultValue,
}) {
  final value = options[key];
  return value is bool ? value : defaultValue;
}

double? maxDoubleOption(Map<String, Object?> options, String key) {
  final value = options[key];
  if (value is num) return value.toDouble();
  if (value is String) return double.tryParse(value);
  return null;
}

Map<String, String?>? _stringMapOption(
  Map<String, Object?> options,
  String key,
) {
  final raw = options[key];
  if (raw is! Map) return null;
  return <String, String?>{
    for (final entry in raw.entries)
      if (entry.key is String) entry.key as String: entry.value?.toString(),
  };
}

Map<String, dynamic>? _dynamicMapOption(
  Map<String, Object?> options,
  String key,
) {
  final raw = options[key];
  if (raw is! Map) return null;
  return <String, dynamic>{
    for (final entry in raw.entries)
      if (entry.key is String) entry.key as String: entry.value,
  };
}

/// Owns MAX's process-global listeners and multiplexes them by request.
///
/// AppLovin MAX only permits one listener per ad class. The event hub is the
/// platform-local equivalent of capsule's global maps, but it keeps generation
/// and routing details out of the core package.
class MaxEventHub {
  MaxEventHub({AppLogger? logger}) : _logger = logger ?? log;

  final AppLogger _logger;
  final MaxRequestRegistry _registry = MaxRequestRegistry();
  bool _installed = false;
  bool _disposed = false;

  void install() {
    if (_installed || _disposed) return;
    _installed = true;

    AppLovinMAX.setInterstitialListener(
      InterstitialListener(
        onAdLoadedCallback: (ad) => _loaded(AdType.interstitial, ad),
        onAdLoadFailedCallback: (adUnitId, error) =>
            _loadFailed(AdType.interstitial, adUnitId, error),
        onAdDisplayedCallback: (ad) => _displayed(AdType.interstitial, ad),
        onAdDisplayFailedCallback: (ad, error) =>
            _displayFailed(AdType.interstitial, ad, error),
        onAdClickedCallback: (ad) => _clicked(AdType.interstitial, ad),
        onAdHiddenCallback: (ad) => _hidden(AdType.interstitial, ad),
        onAdRevenuePaidCallback: (ad) => _paid(AdType.interstitial, ad),
      ),
    );

    AppLovinMAX.setRewardedAdListener(
      RewardedAdListener(
        onAdLoadedCallback: (ad) => _loaded(AdType.rewarded, ad),
        onAdLoadFailedCallback: (adUnitId, error) =>
            _loadFailed(AdType.rewarded, adUnitId, error),
        onAdDisplayedCallback: (ad) => _displayed(AdType.rewarded, ad),
        onAdDisplayFailedCallback: (ad, error) =>
            _displayFailed(AdType.rewarded, ad, error),
        onAdClickedCallback: (ad) => _clicked(AdType.rewarded, ad),
        onAdHiddenCallback: (ad) => _hidden(AdType.rewarded, ad),
        onAdRevenuePaidCallback: (ad) => _paid(AdType.rewarded, ad),
        onAdReceivedRewardCallback: (ad, reward) =>
            _rewarded(AdType.rewarded, ad, reward),
      ),
    );

    AppLovinMAX.setAppOpenAdListener(
      AppOpenAdListener(
        onAdLoadedCallback: (ad) => _loaded(AdType.open, ad),
        onAdLoadFailedCallback: (adUnitId, error) =>
            _loadFailed(AdType.open, adUnitId, error),
        onAdDisplayedCallback: (ad) => _displayed(AdType.open, ad),
        onAdDisplayFailedCallback: (ad, error) =>
            _displayFailed(AdType.open, ad, error),
        onAdClickedCallback: (ad) => _clicked(AdType.open, ad),
        onAdHiddenCallback: (ad) => _hidden(AdType.open, ad),
        onAdRevenuePaidCallback: (ad) => _paid(AdType.open, ad),
      ),
    );

    AppLovinMAX.setWidgetAdViewAdListener(
      WidgetAdViewAdListener(
        onAdLoadedCallback: _registry.onBannerLoaded,
        onAdLoadFailedCallback: _registry.onBannerLoadFailed,
      ),
    );

    _logger.v('✅ [max] global listeners installed');
  }

  bool recoverDismissedShow(AdType type, String adUnitId) {
    final recover = _registry
        .fullscreenFor(type, adUnitId)
        ?._recoverDismissedShow;
    if (recover == null) return false;
    recover();
    return true;
  }

  MaxRequestRegistry get registry => _registry;

  void dispose() {
    if (_disposed) return;
    _disposed = true;
    AppLovinMAX.setInterstitialListener(null);
    AppLovinMAX.setRewardedAdListener(null);
    AppLovinMAX.setAppOpenAdListener(null);
    AppLovinMAX.setWidgetAdViewAdListener(null);
    _registry.dispose();
    _logger.v('🧹 [max] global listeners disposed');
  }

  void _loaded(AdType type, MaxAd ad) {
    _registry.fullscreenFor(type, ad.adUnitId)?.emitLoaded(ad);
  }

  void _loadFailed(AdType type, String adUnitId, MaxError error) {
    final handle = _registry.fullscreenFor(type, adUnitId);
    if (handle == null) return;
    _registry.unregisterFullscreen(handle);
    handle.emitLoadFailed(error);
  }

  void _displayed(AdType type, MaxAd ad) {
    _registry.fullscreenFor(type, ad.adUnitId)?.emitDisplayed(ad);
  }

  void _displayFailed(AdType type, MaxAd ad, MaxError error) {
    _registry.fullscreenFor(type, ad.adUnitId)?.emitDisplayFailed(ad, error);
  }

  void _hidden(AdType type, MaxAd ad) {
    _registry.fullscreenFor(type, ad.adUnitId)?.emitHidden(ad);
  }

  void _clicked(AdType type, MaxAd ad) {
    _registry.fullscreenFor(type, ad.adUnitId)?.emitClicked(ad);
  }

  void _paid(AdType type, MaxAd ad) {
    _registry.fullscreenFor(type, ad.adUnitId)?.emitPaid(ad);
  }

  void _rewarded(AdType type, MaxAd ad, MaxReward reward) {
    _registry.fullscreenFor(type, ad.adUnitId)?.emitRewarded(reward);
  }
}

/// Routes MAX callbacks to the request that owns the SDK event.
///
/// MAX fullscreen listeners are global and only carry an `adUnitId`. Widget
/// preload listeners carry an `adViewId` after preload starts. This registry is
/// the single place that translates those SDK identifiers back into our
/// stable handles.
class MaxRequestRegistry {
  final Map<String, MaxFullscreenHandle> _fullscreen = {};
  final Map<AdViewId, MaxBannerHandle> _bannersById = {};
  final Map<String, MaxBannerHandle> _bannersByKey = {};
  bool _disposed = false;

  bool registerFullscreen(MaxFullscreenHandle handle) {
    if (_disposed) return false;
    final key = _fullscreenKey(handle.type, handle.adUnitId);
    final owner = _fullscreen[key];
    if (owner != null && !identical(owner, handle)) return false;
    _fullscreen[key] = handle;
    return true;
  }

  MaxFullscreenHandle? fullscreenFor(AdType type, String adUnitId) {
    return _fullscreen[_fullscreenKey(type, adUnitId)];
  }

  void unregisterFullscreen(MaxFullscreenHandle handle) {
    final key = _fullscreenKey(handle.type, handle.adUnitId);
    if (identical(_fullscreen[key], handle)) {
      _fullscreen.remove(key);
    }
  }

  bool registerBanner(MaxBannerHandle handle) {
    if (_disposed) return false;
    final key = _bannerKey(handle.adUnitId, handle.adFormat.value);
    final owner = _bannersByKey[key];
    if (owner != null && !identical(owner, handle)) return false;
    _bannersByKey[key] = handle;
    return true;
  }

  bool bindBannerId(MaxBannerHandle handle, AdViewId adViewId) {
    if (_disposed) return false;
    final key = _bannerKey(handle.adUnitId, handle.adFormat.value);
    if (!identical(_bannersByKey[key], handle)) return false;
    _bannersByKey.remove(key);
    _bannersById[adViewId] = handle;
    handle.adViewId = adViewId;
    final callback = handle._earlyCallbacks[adViewId];
    handle._earlyCallbacks.clear();
    callback?.call();
    return true;
  }

  MaxBannerHandle? bannerForAd(MaxAd ad) {
    final adViewId = ad.adViewId;
    return adViewId == null
        ? _bannersByKey[_bannerKey(ad.adUnitId, ad.adFormat)]
        : _bannersById[adViewId];
  }

  MaxBannerHandle? bannerForFailure(String adUnitId, MaxError error) {
    final adViewId = error.adViewId;
    if (adViewId != null) return _bannersById[adViewId];
    return [
      ..._bannersByKey.values,
      ..._bannersById.values,
    ].where((handle) => handle.adUnitId == adUnitId).singleOrNull;
  }

  void onBannerLoaded(MaxAd ad) {
    final owner = bannerForAd(ad);
    if (owner != null) {
      owner.emitLoaded(ad);
      return;
    }
    final id = ad.adViewId;
    final pending = _bannersByKey[_bannerKey(ad.adUnitId, ad.adFormat)];
    if (id != null && pending != null) {
      pending._earlyCallbacks.putIfAbsent(
        id,
        () =>
            () => pending.emitLoaded(ad),
      );
    }
  }

  void onBannerLoadFailed(String adUnitId, MaxError error) {
    void fail(MaxBannerHandle handle) {
      unregisterBanner(handle);
      handle.emitLoadFailed(error);
    }

    final owner = bannerForFailure(adUnitId, error);
    if (owner != null) {
      fail(owner);
      return;
    }
    final id = error.adViewId;
    if (id == null) return;
    // Native may send the event before preload returns its view ID.
    // Match it only once the pending request binds that exact ID.
    for (final pending in _bannersByKey.values) {
      if (pending.adUnitId == adUnitId) {
        pending._earlyCallbacks.putIfAbsent(
          id,
          () =>
              () => fail(pending),
        );
      }
    }
  }

  void unregisterBanner(MaxBannerHandle handle) {
    final adViewId = handle.adViewId;
    if (adViewId != null && identical(_bannersById[adViewId], handle)) {
      _bannersById.remove(adViewId);
    }
    final key = _bannerKey(handle.adUnitId, handle.adFormat.value);
    if (identical(_bannersByKey[key], handle)) {
      _bannersByKey.remove(key);
    }
    handle._earlyCallbacks.clear();
  }

  void dispose() {
    if (_disposed) return;
    _disposed = true;
    for (final handle in _fullscreen.values.toSet()) {
      handle.dispose();
    }
    for (final handle in _bannersById.values.toSet()) {
      handle.dispose();
    }
    for (final handle in _bannersByKey.values.toSet()) {
      handle.dispose();
    }
    _fullscreen.clear();
    _bannersById.clear();
    _bannersByKey.clear();
  }

  String _fullscreenKey(AdType type, String adUnitId) {
    return '${type.name}:$adUnitId';
  }

  String _bannerKey(String adUnitId, String adFormat) {
    return '$adUnitId:$adFormat';
  }
}
