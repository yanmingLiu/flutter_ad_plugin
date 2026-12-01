/// CloudX (official `cloudx_flutter` SDK) platform implementation for
/// `flutter_ad_core`.
///
/// Supports CloudX interstitial and rewarded ads only. The package wraps the
/// process-global CloudX listeners into the core's per-placement load/cache
/// lifecycle and keeps the same single-file shape as the other platform
/// packages.
library;

import 'dart:async';

import 'package:cloudx_flutter/cloudx.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_ad_core/models.dart';
import 'package:flutter_ad_core/platform.dart';

export 'package:flutter_ad_core/flutter_ad_core.dart';

/// Normalized error surfaced by CloudX load, show, or initialization.
class CloudXAdError implements Exception {
  const CloudXAdError(this.message, {this.code, this.codeName});

  /// Numeric CloudX error code when the SDK reported one.
  final int? code;

  /// CloudX's own name for [code], such as `NO_FILL`.
  final String? codeName;

  final String message;

  @override
  String toString() => code == null
      ? 'CloudXAdError($message)'
      : 'CloudXAdError(${codeName == null ? code : '$codeName[$code]'}: $message)';
}

/// Parses a raw CloudX revenue value into micros (`raw * 1e6`).
///
/// CloudX reports revenue in USD. A valid `0` is preserved; `null`, empty
/// strings, negative numbers, `NaN`, and `Infinity` return `null`.
double? parseCloudXRevenueMicros(Object? raw) {
  final double? parsed;
  if (raw == null) {
    return null;
  } else if (raw is num) {
    parsed = raw.toDouble();
  } else if (raw is String) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return null;
    parsed = double.tryParse(trimmed);
  } else {
    return null;
  }

  if (parsed == null || !parsed.isFinite || parsed < 0) {
    return null;
  }
  if (parsed == 0) {
    return 0.0;
  }
  return parsed * 1000000.0;
}

String? _normalizedString(Object? value) {
  if (value is! String) return null;
  final trimmed = value.trim();
  return trimmed.isEmpty ? null : trimmed;
}

/// Optional privacy values forwarded to the CloudX SDK before initialization.
///
/// A null field is left untouched; no consent value is hardcoded by this
/// package. CloudX also reads IAB TCF/GPP/US Privacy strings written by the
/// host's CMP.
class CloudXPrivacyConfig {
  const CloudXPrivacyConfig({this.hasUserConsent, this.doNotSell});

  final bool? hasUserConsent;
  final bool? doNotSell;
}

/// Injectable seam over the `cloudx_flutter` static API.
///
/// Hosts normally do not need this; it exists so the adapter's lifecycle can be
/// tested without a real SDK or platform channel.
abstract interface class CloudXGateway {
  Future<CloudXInitializationResult> initialize({required String appKey});

  Future<String> getVersion();

  void setMinLogLevel(CloudXLogLevel level);

  void setHasUserConsent(bool? value);

  void setDoNotSell(bool? value);

  Future<bool> showMediationDebugger();

  void setInterstitialListener(CloudXInterstitialListener? listener);

  void setRewardedListener(CloudXRewardedListener? listener);

  void loadInterstitial({required String adUnitId});

  void loadRewarded({required String adUnitId});

  Future<bool> isInterstitialReady({required String adUnitId});

  Future<bool> isRewardedReady({required String adUnitId});

  void showInterstitial({required String adUnitId, String? placement});

  void showRewarded({required String adUnitId, String? placement});

  void destroyInterstitial({required String adUnitId});

  void destroyRewarded({required String adUnitId});
}

class _NativeCloudXGateway implements CloudXGateway {
  const _NativeCloudXGateway();

  @override
  Future<CloudXInitializationResult> initialize({required String appKey}) =>
      CloudX.initialize(appKey: appKey);

  @override
  Future<String> getVersion() => CloudX.getVersion();

  @override
  void setMinLogLevel(CloudXLogLevel level) => CloudX.setMinLogLevel(level);

  @override
  void setHasUserConsent(bool? value) => CloudX.setHasUserConsent(value);

  @override
  void setDoNotSell(bool? value) => CloudX.setDoNotSell(value);

  @override
  Future<bool> showMediationDebugger() => CloudX.showMediationDebugger();

  @override
  void setInterstitialListener(CloudXInterstitialListener? listener) =>
      CloudX.setInterstitialListener(listener);

  @override
  void setRewardedListener(CloudXRewardedListener? listener) =>
      CloudX.setRewardedListener(listener);

  @override
  void loadInterstitial({required String adUnitId}) =>
      CloudX.loadInterstitial(adUnitId: adUnitId);

  @override
  void loadRewarded({required String adUnitId}) =>
      CloudX.loadRewarded(adUnitId: adUnitId);

  @override
  Future<bool> isInterstitialReady({required String adUnitId}) =>
      CloudX.isInterstitialReady(adUnitId: adUnitId);

  @override
  Future<bool> isRewardedReady({required String adUnitId}) =>
      CloudX.isRewardedReady(adUnitId: adUnitId);

  @override
  void showInterstitial({required String adUnitId, String? placement}) =>
      CloudX.showInterstitial(adUnitId: adUnitId, placement: placement);

  @override
  void showRewarded({required String adUnitId, String? placement}) =>
      CloudX.showRewarded(adUnitId: adUnitId, placement: placement);

  @override
  void destroyInterstitial({required String adUnitId}) =>
      CloudX.destroyInterstitial(adUnitId: adUnitId);

  @override
  void destroyRewarded({required String adUnitId}) =>
      CloudX.destroyRewarded(adUnitId: adUnitId);
}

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

  /// One pending load per ad unit; CloudX callbacks only carry the unit id.
  final Map<String, _CloudXPendingLoad> _pendingByUnit = {};

  final Map<String, CloudXAdHandle> _activeByUnit = {};
  final Map<String, CloudXAdHandle> _retainedByPlacement = {};
  final Set<String> _shownUnits = {};
  final Set<String> _reusedShowUnits = {};

  /// Unit id -> format, used to pick destroyInterstitial/destroyRewarded.
  final Map<String, AdType> _unitTypes = {};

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
      !_disposed &&
      !_pendingByUnit.containsKey(unitId) &&
      !_activeByUnit.containsKey(unitId);

  void registerPending(_CloudXPendingLoad pending) {
    if (_disposed) return;
    _unitTypes[pending.unitId] = pending.type;
    _pendingByUnit[pending.unitId] = pending;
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
    if (!_shownUnits.add(handle.adUnitId)) {
      _reusedShowUnits.add(handle.adUnitId);
    }
    if (handle.type == AdType.interstitial) {
      _gateway.showInterstitial(
        adUnitId: handle.adUnitId,
        placement: placement,
      );
    } else if (handle.type == AdType.rewarded) {
      _gateway.showRewarded(adUnitId: handle.adUnitId, placement: placement);
    }
  }

  Future<bool> isReady(CloudXAdHandle handle) async {
    if (_disposed || handle.disposed) return false;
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
    final pending = _pendingByUnit[unitId];
    if (pending == null || pending.handleId != handleId) return;
    _pendingByUnit.remove(unitId);
    _destroyUnit(unitId, force: true);
  }

  void releaseHandle(CloudXAdHandle handle) {
    if (handle.disposed) return;
    _retainedByPlacement.remove(handle.showPlacement);
    handle.abortShow('CloudX handle disposed');
    handle.disposeContext();
    final unit = handle.adUnitId;
    if (identical(_activeByUnit[unit], handle)) {
      _activeByUnit.remove(unit);
    }
    if (!handle.nativeDestroyed) {
      handle.nativeDestroyed = true;
      _destroyUnit(unit);
    }
  }

  bool recoverDismissedShow() {
    for (final handle in _activeByUnit.values.toList()) {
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
    final pending = _pendingByUnit[unitId];
    if (_disposed || pending == null || pending.type != type) return;

    _pendingByUnit.remove(unitId);
    final handle = CloudXAdHandle(
      adHandle: pending.handleId,
      type: type,
      adUnitId: unitId,
      loadedNetwork: _normalizedString(ad.networkName),
      estimatedRevenue: parseCloudXRevenueMicros(ad.revenue),
    )..onCallback = pending.onCallback;

    _activeByUnit[unitId] = handle;
    pending.onLoaded(handle);
  }

  void _onLoadFailed(AdType type, String unitId, CloudXError error) {
    final pending = _pendingByUnit[unitId];
    if (pending == null || pending.type != type) return;
    _pendingByUnit.remove(unitId);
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
    final retained = _retainedByPlacement[placement];
    if (retained != null &&
        retained.adUnitId == ad.adUnitId &&
        retained.type == type) {
      retained.emitPaid(ad);
      return;
    }
    _activeFor(type, ad)?.emitPaid(ad);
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

    _activeByUnit.remove(handle.adUnitId);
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
    handle.emitShowFailed(
      errorCode: error.code,
      errorMessage: error.message,
      ad: ad,
    );
    if (handle.showFailed) releaseHandle(handle);
  }

  void _onExpiredReloaded(AdType type, CloudXAd replacement) {
    final handle = _activeByUnit[replacement.adUnitId];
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

  CloudXAdHandle? _activeFor(AdType type, CloudXAd ad) {
    final handle = _activeByUnit[ad.adUnitId];
    if (handle == null || handle.disposed || handle.type != type) return null;
    final eventPlacement = _normalizedString(ad.placement);
    final expected = handle.showPlacement;
    if (expected == null) return null;
    if (eventPlacement == expected) return handle;
    if (eventPlacement == null && !_reusedShowUnits.contains(ad.adUnitId)) {
      return handle;
    }
    _logger.v(
      '⚠️ [cloudx] ignored unmatched show callback: unit=${ad.adUnitId}',
    );
    return null;
  }

  void _destroyUnit(String unitId, {bool force = false}) {
    if (!force) {
      if (_pendingByUnit.containsKey(unitId) ||
          _activeByUnit.containsKey(unitId)) {
        return;
      }
    }
    final type = _unitTypes.remove(unitId);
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

    final pendingLoads = List<_CloudXPendingLoad>.of(_pendingByUnit.values);
    _pendingByUnit.clear();
    for (final pending in pendingLoads) {
      pending.onFailed(StateError('CloudXPlatform has been disposed'));
    }

    final handles = [..._activeByUnit.values, ..._retainedByPlacement.values];
    _activeByUnit.clear();
    _retainedByPlacement.clear();
    for (final handle in handles) {
      handle.abortShow('CloudXPlatform has been disposed');
      handle.disposeContext();
    }

    for (final unitId in _unitTypes.keys.toList()) {
      _destroyUnit(unitId, force: true);
    }
    _unitTypes.clear();
    _logger.v('🧹 [cloudx] global listeners disposed');
  }
}

/// CloudX platform bundle.
///
/// Native CloudX listeners are process-global, so only one live
/// [CloudXPlatform] may exist per process.
class CloudXPlatform implements AdPlatform {
  CloudXPlatform({
    required this.appKey,
    this.logEnabled = false,
    this.privacy,
    this.lateRevenueRetention = const Duration(seconds: 30),
    this.displayWatchdog = const Duration(seconds: 10),
    @visibleForTesting CloudXGateway? gateway,
    AppLogger? logger,
  }) : _logger = logger ?? log {
    if (appKey.trim().isEmpty) {
      throw ArgumentError.value(appKey, 'appKey', 'CloudX app key is required');
    }
    if (lateRevenueRetention.isNegative) {
      throw ArgumentError.value(
        lateRevenueRetention,
        'lateRevenueRetention',
        'Retention duration must not be negative',
      );
    }
    if (displayWatchdog <= Duration.zero) {
      throw ArgumentError.value(
        displayWatchdog,
        'displayWatchdog',
        'Display watchdog must be positive',
      );
    }
    if (_active != null) {
      throw StateError(
        'Only one live CloudXPlatform is supported per process because '
        'cloudx_flutter installs process-global interstitial/rewarded listeners.',
      );
    }

    _active = this;
    _gateway = gateway ?? const _NativeCloudXGateway();
    _eventHub = _CloudXEventHub(
      gateway: _gateway,
      lateRevenueRetention: lateRevenueRetention,
      displayWatchdog: displayWatchdog,
      logger: _logger,
    );
  }

  static CloudXPlatform? _active;

  final String appKey;
  final bool logEnabled;
  final CloudXPrivacyConfig? privacy;
  final Duration lateRevenueRetention;
  final Duration displayWatchdog;
  final AppLogger _logger;

  late final CloudXGateway _gateway;
  late final _CloudXEventHub _eventHub;

  AdInitializationStatus _initializationStatus = const AdInitializationStatus(
    state: AdInitializationState.notStarted,
  );
  String? _sdkVersion;
  Future<void>? _initializing;
  bool _disposed = false;

  /// Latest SDK initialization status.
  AdInitializationStatus get initializationStatus => _initializationStatus;

  /// Native SDK version from the last successful [init].
  String? get sdkVersion => _sdkVersion;

  @override
  AdSource get source => AdSource.cloudx;

  @override
  Future<void> init() async {
    if (_disposed) {
      throw StateError(
        'CloudXPlatform has been disposed and cannot be reused.',
      );
    }
    if (_initializationStatus.isSuccess) return;
    final pending = _initializing;
    if (pending != null) return pending;

    final future = _performInit();
    _initializing = future;
    try {
      await future;
    } finally {
      if (identical(_initializing, future)) _initializing = null;
    }
  }

  Future<void> _performInit() async {
    _initializationStatus = const AdInitializationStatus(
      state: AdInitializationState.initializing,
    );
    _eventHub.install();
    _gateway.setMinLogLevel(
      logEnabled ? CloudXLogLevel.verbose : CloudXLogLevel.none,
    );

    final privacy = this.privacy;
    if (privacy?.hasUserConsent != null) {
      _gateway.setHasUserConsent(privacy!.hasUserConsent);
    }
    if (privacy?.doNotSell != null) {
      _gateway.setDoNotSell(privacy!.doNotSell);
    }

    try {
      final result = await _gateway.initialize(appKey: appKey);
      if (_disposed) {
        throw StateError('CloudXPlatform was disposed during initialization.');
      }
      if (!result.success) {
        throw CloudXAdError(
          result.message ?? 'CloudX initialization failed',
          code: result.errorCode,
          codeName: result.errorCodeName,
        );
      }

      try {
        _sdkVersion = _normalizedString(await _gateway.getVersion());
      } catch (_) {
        // Version metadata is diagnostic only.
      }
      _initializationStatus = const AdInitializationStatus(
        state: AdInitializationState.succeeded,
      );
    } catch (error) {
      if (!_disposed) {
        _initializationStatus = AdInitializationStatus(
          state: AdInitializationState.failed,
          error: error,
        );
      }
      rethrow;
    }
  }

  /// Releases a show whose native presentation has already been dismissed.
  ///
  /// Call only after the host has confirmed that the CloudX view is gone
  /// and the SDK did not deliver its hidden callback.
  bool recoverDismissedShow() => _eventHub.recoverDismissedShow();

  /// Opens the native CloudX Mediation Debugger.
  ///
  /// Returns `false` until initialization has completed.
  Future<bool> showDebugger() async {
    if (_disposed) {
      throw StateError('CloudXPlatform has been disposed.');
    }
    return _gateway.showMediationDebugger();
  }

  @override
  List<FullscreenAdAdapter> get fullscreenAdapters => [
    _CloudXFullscreenAdapter(
      type: AdType.interstitial,
      eventHub: _eventHub,
      logger: _logger,
    ),
    _CloudXFullscreenAdapter(
      type: AdType.rewarded,
      eventHub: _eventHub,
      logger: _logger,
    ),
  ];

  @override
  List<InlineAdAdapter> get inlineAdapters => const [];

  @override
  Widget? bannerWidget(Object ad) => null;

  @override
  Widget? nativeWidget(Object ad, {double height = 280, bool expand = false}) =>
      null;

  @override
  void dispose() {
    if (_disposed) {
      if (identical(_active, this)) _active = null;
      return;
    }
    _disposed = true;
    _initializing = null;
    _sdkVersion = null;
    _initializationStatus = const AdInitializationStatus(
      state: AdInitializationState.notStarted,
    );
    _eventHub.dispose();
    if (identical(_active, this)) _active = null;
  }
}

class _CloudXFullscreenAdapter implements FullscreenAdAdapter {
  _CloudXFullscreenAdapter({
    required this.type,
    required _CloudXEventHub eventHub,
    AppLogger? logger,
  }) : _eventHub = eventHub,
       _logger = logger ?? log {
    if (type != AdType.interstitial && type != AdType.rewarded) {
      throw ArgumentError.value(
        type,
        'type',
        'CloudX only supports interstitial and rewarded fullscreen ads',
      );
    }
  }

  @override
  final AdType type;

  final _CloudXEventHub _eventHub;
  final AppLogger _logger;

  @override
  AdSource get source => AdSource.cloudx;

  @override
  Future<AdLoadResult<Object>> load({
    required PlacementType placement,
    required AdUnitConfig unit,
    required Duration timeout,
    required String eventName,
    bool renderAsFullscreen = false,
    CancellationToken? cancellationToken,
    void Function(AdRawCallback callback)? onCallback,
    void Function(Object ad, AdType type, String adUnitId)? onLateAdLoaded,
  }) async {
    final unitId = unit.id.trim();
    if (unitId.isEmpty) {
      return AdLoadResult.failure(
        type: type,
        adUnitId: unit.id,
        error: ArgumentError.value(
          unit.id,
          'unit.id',
          'CloudX ad unit id must not be empty',
        ),
      );
    }
    if (_eventHub._disposed) {
      return AdLoadResult.failure(
        type: type,
        adUnitId: unit.id,
        error: StateError('CloudXPlatform has been disposed'),
      );
    }
    if (cancellationToken?.isCancelled ?? false) {
      return AdLoadResult.failure(
        type: type,
        adUnitId: unit.id,
        error: 'cancelled',
      );
    }
    if (!_eventHub.canStartLoad(unitId)) {
      return AdLoadResult.failure(
        type: type,
        adUnitId: unit.id,
        error: StateError(
          'CloudX ad unit "$unitId" already has a load in flight or an '
          'unconsumed ad. CloudX callbacks are keyed by ad unit id, so a '
          'second request for the same unit is rejected.',
        ),
      );
    }

    final adHandle = _eventHub.nextHandleId(type);
    final completer = Completer<AdLoadResult<Object>>();

    final pending = _CloudXPendingLoad(
      handleId: adHandle,
      type: type,
      unitId: unitId,
      onCallback: onCallback,
      onLoaded: (handle) {
        if (completer.isCompleted) {
          if (!(cancellationToken?.isCancelled ?? false) &&
              onLateAdLoaded != null) {
            onLateAdLoaded(handle, type, unit.id);
          } else {
            _eventHub.releaseHandle(handle);
          }
          return;
        }
        completer.complete(
          AdLoadResult.success(
            ad: handle,
            type: type,
            adUnitId: unit.id,
            network: handle.loadedNetwork,
            estimatedRevenue: handle.estimatedRevenue,
          ),
        );
      },
      onFailed: (error) {
        if (completer.isCompleted) return;
        completer.complete(
          AdLoadResult.failure(type: type, adUnitId: unit.id, error: error),
        );
      },
    );
    _eventHub.registerPending(pending);

    final timer = Timer(timeout, () {
      if (completer.isCompleted) return;
      _logger.v(
        '❌ [adapter_load] timeout: source=$source type=${type.name} '
        'id=$unitId timeout=${timeout.inSeconds}s',
      );
      completer.complete(
        AdLoadResult.failure(
          type: type,
          adUnitId: unit.id,
          error: TimeoutException('${type.name} ad load timeout'),
        ),
      );
    });

    final removeCancellationListener = cancellationToken?.addListener(() {
      if (completer.isCompleted) return;
      completer.complete(
        AdLoadResult.failure(type: type, adUnitId: unit.id, error: 'cancelled'),
      );
    });

    try {
      _eventHub.loadSdk(type, unitId);
    } catch (error) {
      _logger.v(
        '❌ [adapter_load] failed: source=$source type=${type.name} '
        'id=$unitId error=$error',
      );
      _eventHub.abortPending(unitId, adHandle);
      if (!completer.isCompleted) {
        completer.complete(
          AdLoadResult.failure(type: type, adUnitId: unit.id, error: error),
        );
      }
    }

    return completer.future.whenComplete(() {
      timer.cancel();
      removeCancellationListener?.call();
    });
  }

  @override
  Future<AdShowResult> show({
    required PlacementType placement,
    BuildContext? context,
    required String eventName,
    required Object ad,
    VoidCallback? onAdShowed,
    VoidCallback? onClosed,
    int closePassThroughPercent = 0,
    void Function(AdRawCallback callback)? onCallback,
  }) async {
    if (ad is! CloudXAdHandle ||
        ad.disposed ||
        ad.dismissed ||
        ad.showFailed ||
        ad.type != type ||
        _eventHub._disposed) {
      return AdShowResult.failure(
        error: StateError('Invalid or disposed CloudX fullscreen handle'),
        errorReason: 'invalid_cloudx_fullscreen_handle',
      );
    }

    final handle = ad;
    final ready = await _eventHub.isReady(handle);
    if (handle.disposed || _eventHub._disposed) {
      return AdShowResult.failure(errorReason: 'cloudx_handle_disposed');
    }
    if (handle.showPlacement != null) {
      return AdShowResult.failure(errorReason: 'cloudx_handle_already_showing');
    }
    if (!ready) {
      handle.onCallback = onCallback;
      handle.emitShowFailed(errorMessage: 'CloudX ad is not ready');
      _eventHub.releaseHandle(handle);
      return AdShowResult.failure(
        error: StateError('CloudX ad is not ready'),
        errorReason: 'ad_not_ready',
      );
    }

    final completer = Completer<AdShowResult>();
    // CloudX echoes this tracking field in its show callbacks. Core retains
    // the original business placement independently.
    final showPlacement = '${placement.name}:${handle.adHandle}';
    handle.showPlacement = showPlacement;
    handle.attachShow(
      onCallback: onCallback,
      onAdShowed: onAdShowed,
      onClosed: onClosed,
      onDismissedComplete: () {
        if (!completer.isCompleted) completer.complete(AdShowResult.success());
      },
      onShowFailedComplete: (code, message) {
        if (completer.isCompleted) return;
        final reason = message ?? 'show_failed';
        completer.complete(
          AdShowResult.failure(
            error: CloudXAdError(reason, code: code),
            errorReason: reason,
          ),
        );
      },
      watchdog: _eventHub.displayWatchdog,
      onWatchdog: () {
        handle.emitShowFailed(errorMessage: 'cloudx_show_timeout');
        _eventHub.releaseHandle(handle);
      },
    );

    try {
      _eventHub.showSdk(handle, showPlacement);
    } catch (error) {
      handle.emitShowFailed(errorMessage: error.toString());
      _eventHub.releaseHandle(handle);
    }

    return completer.future;
  }

  @override
  void dispose(Object ad) {
    if (ad is CloudXAdHandle) _eventHub.releaseHandle(ad);
  }
}
