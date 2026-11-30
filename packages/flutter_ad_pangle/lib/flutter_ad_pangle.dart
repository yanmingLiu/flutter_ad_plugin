/// Pangle (Ads-Global-M / pag-sdk-m) platform implementation.
///
/// Wraps the native `flutter_ad_pangle/methods` MethodChannel and
/// `flutter_ad_pangle/events` EventChannel into `flutter_ad_core`'s
/// [AdPlatform] and [FullscreenAdAdapter] contracts.
library;

import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_ad_core/models.dart';
import 'package:flutter_ad_core/platform.dart';

export 'package:flutter_ad_core/flutter_ad_core.dart';

/// Default MethodChannel name shared with native iOS and Android plugins.
const String pangleMethodChannelName = 'flutter_ad_pangle/methods';

/// Default EventChannel name shared with native iOS and Android plugins.
const String pangleEventChannelName = 'flutter_ad_pangle/events';

/// Optional privacy configuration forwarded to Pangle SDK initialization.
///
/// All fields are nullable so unset fields leave native SDK defaults untouched
/// and no consent value is ever hardcoded.
class PanglePrivacyConfig {
  const PanglePrivacyConfig({
    this.childDirected,
    this.gdprConsent,
    this.doNotSell,
    this.paConsent,
  });

  final int? childDirected;
  final int? gdprConsent;
  final int? doNotSell;
  final int? paConsent;

  /// Returns a map containing only non-null fields, or `null` if empty.
  Map<String, int>? toMap() {
    final map = <String, int>{
      'childDirected': ?childDirected,
      'gdprConsent': ?gdprConsent,
      'doNotSell': ?doNotSell,
      'paConsent': ?paConsent,
    };
    return map.isEmpty ? null : map;
  }
}

/// Metadata returned by native Pangle SDK initialization.
class PangleInitializationInfo {
  const PangleInitializationInfo({
    this.sdkVersion,
    this.mediationVersion,
    this.isMediationWorkable = false,
  });

  final String? sdkVersion;
  final String? mediationVersion;
  final bool isMediationWorkable;

  factory PangleInitializationInfo.fromMap(Map<Object?, Object?>? map) {
    if (map == null) {
      return const PangleInitializationInfo();
    }
    return PangleInitializationInfo(
      sdkVersion: _trimmedString(map['sdkVersion']),
      mediationVersion: _trimmedString(map['mediationVersion']),
      isMediationWorkable: map['isMediationWorkable'] == true,
    );
  }
}

/// Result returned by [PanglePlatform.showDebugger].
class PangleDebuggerResult {
  const PangleDebuggerResult({required this.supported, this.message});

  final bool supported;
  final String? message;

  factory PangleDebuggerResult.fromMap(Map<Object?, Object?>? map) {
    return PangleDebuggerResult(
      supported: map?['supported'] == true,
      message: _trimmedString(map?['message']),
    );
  }
}

/// Normalized error surfaced by Pangle load or show operations.
class PangleAdError implements Exception {
  const PangleAdError(this.message, {this.code});

  final int? code;
  final String message;

  @override
  String toString() =>
      code == null ? 'PangleAdError($message)' : 'PangleAdError($code, $message)';
}

/// Result of a dependency or SDK threshold check in [PangleDependencyValidator].
class PangleDependencyValidationResult {
  const PangleDependencyValidationResult({
    required this.isValid,
    this.reason,
  });

  final bool isValid;
  final String? reason;
}

/// Pure-Dart validator for Pangle mediation SDK dependency boundaries.
abstract final class PangleDependencyValidator {
  /// Minimum iOS `Ads-Global-M` mediation version required by Moloco adapter.
  static const String minIosMolocoMediationVersion = '8.4.7.0';

  /// Minimum Android `pag-sdk-m` mediation version required by Moloco adapter.
  static const String minAndroidMolocoMediationVersion = '8.2.6.6';

  /// Validates whether [mediationVersion] satisfies the Moloco adapter's
  /// minimum Pangle mediation SDK threshold on [platform].
  static PangleDependencyValidationResult validateMolocoSdkThreshold({
    required TargetPlatform platform,
    required String? mediationVersion,
    required bool hasMolocoAdapter,
  }) {
    if (!hasMolocoAdapter) {
      return const PangleDependencyValidationResult(isValid: true);
    }

    final threshold = switch (platform) {
      TargetPlatform.iOS => minIosMolocoMediationVersion,
      TargetPlatform.android => minAndroidMolocoMediationVersion,
      _ => null,
    };
    if (threshold == null) {
      return PangleDependencyValidationResult(
        isValid: false,
        reason: 'Unsupported platform for Moloco adapter: ${platform.name}',
      );
    }

    final rawVersion = mediationVersion?.trim();
    if (rawVersion == null || rawVersion.isEmpty) {
      return PangleDependencyValidationResult(
        isValid: false,
        reason:
            'Missing Pangle mediationVersion; Moloco requires >= $threshold on ${platform.name}.',
      );
    }

    final comparison = compareVersions(rawVersion, threshold);
    if (comparison == null) {
      return PangleDependencyValidationResult(
        isValid: false,
        reason:
            'Invalid Pangle mediationVersion "$rawVersion"; Moloco requires >= $threshold on ${platform.name}.',
      );
    }

    if (comparison < 0) {
      return PangleDependencyValidationResult(
        isValid: false,
        reason:
            'Pangle mediationVersion $rawVersion is below $threshold required by Moloco on ${platform.name}.',
      );
    }

    return const PangleDependencyValidationResult(isValid: true);
  }

  /// Compares two dotted numeric version strings (ignoring optional `-suffix`).
  ///
  /// Returns `null` if either version contains non-numeric components.
  static int? compareVersions(String left, String right) {
    final leftParts = _parseVersionParts(left);
    final rightParts = _parseVersionParts(right);
    if (leftParts == null || rightParts == null) {
      return null;
    }

    final maxLength = leftParts.length > rightParts.length
        ? leftParts.length
        : rightParts.length;
    for (var i = 0; i < maxLength; i++) {
      final a = i < leftParts.length ? leftParts[i] : 0;
      final b = i < rightParts.length ? rightParts[i] : 0;
      if (a != b) {
        return a.compareTo(b);
      }
    }
    return 0;
  }

  static List<int>? _parseVersionParts(String version) {
    final core = version.trim().split(RegExp(r'[-+]')).first;
    if (core.isEmpty) return null;
    final segments = core.split('.');
    final parsed = <int>[];
    for (final segment in segments) {
      final value = int.tryParse(segment);
      if (value == null || value < 0) return null;
      parsed.add(value);
    }
    return parsed.isEmpty ? null : parsed;
  }
}

/// Parses a raw native `revenue` (`num` or `String`) into micros (`raw * 1e6`).
///
/// Rejects `null`, empty strings, negative numbers, `NaN`, and `Infinity`.
/// Valid `0` returns `0.0`. Conversion happens only once here in Dart.
double? parsePangleRevenueMicros(Object? raw) {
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

String? _trimmedString(Object? value) {
  if (value is! String) return null;
  final trimmed = value.trim();
  return trimmed.isEmpty ? null : trimmed;
}

int? _parseInt(Object? value) {
  if (value is num) return value.toInt();
  if (value is String) return int.tryParse(value.trim());
  return null;
}

/// Pangle platform bundle.
///
/// Native `flutter_ad_pangle/methods` and `flutter_ad_pangle/events` channels
/// are process-global, so only one live [PanglePlatform] may exist at a time.
class PanglePlatform implements AdPlatform {
  PanglePlatform({
    required this.appId,
    this.logEnabled = false,
    this.privacy,
    this.lateRevenueRetention = const Duration(seconds: 30),
    MethodChannel? methodChannel,
    EventChannel? eventChannel,
    AppLogger? logger,
  }) : _logger = logger ?? log {
    if (appId.trim().isEmpty) {
      throw ArgumentError.value(appId, 'appId', 'Pangle app id is required');
    }
    if (lateRevenueRetention.isNegative) {
      throw ArgumentError.value(
        lateRevenueRetention,
        'lateRevenueRetention',
        'Retention duration must not be negative',
      );
    }
    if (_active != null) {
      throw StateError(
        'Only one live PanglePlatform is supported per process because '
        'flutter_ad_pangle binds process-global MethodChannel/EventChannel handlers.',
      );
    }

    _active = this;
    _methodChannel =
        methodChannel ?? const MethodChannel(pangleMethodChannelName);
    _eventChannel = eventChannel ?? const EventChannel(pangleEventChannelName);
    _eventHub = PangleEventHub(
      methodChannel: _methodChannel,
      eventChannel: _eventChannel,
      lateRevenueRetention: lateRevenueRetention,
      logger: _logger,
    );
  }

  static PanglePlatform? _active;

  final String appId;
  final bool logEnabled;
  final PanglePrivacyConfig? privacy;
  final Duration lateRevenueRetention;
  final AppLogger _logger;

  late final MethodChannel _methodChannel;
  late final EventChannel _eventChannel;
  late final PangleEventHub _eventHub;

  AdInitializationStatus _initializationStatus = const AdInitializationStatus(
    state: AdInitializationState.notStarted,
  );
  PangleInitializationInfo? _initializationInfo;
  Future<void>? _initializing;
  bool _disposed = false;

  /// Latest SDK initialization status.
  AdInitializationStatus get initializationStatus => _initializationStatus;

  /// Native SDK version and mediation metadata from the last successful [init].
  PangleInitializationInfo? get initializationInfo => _initializationInfo;

  @override
  AdSource get source => AdSource.pangle;

  /// Initializes the Pangle Mediation SDK.
  ///
  /// Failed attempts record [AdInitializationState.failed] with the error and
  /// allow subsequent retries by calling [init] again.
  @override
  Future<void> init() async {
    if (_disposed) {
      throw StateError('PanglePlatform has been disposed and cannot be reused.');
    }
    if (_initializationStatus.isSuccess) {
      return;
    }
    final pending = _initializing;
    if (pending != null) {
      return pending;
    }

    final future = _performInit();
    _initializing = future;
    try {
      await future;
    } finally {
      if (identical(_initializing, future)) {
        _initializing = null;
      }
    }
  }

  Future<void> _performInit() async {
    _initializationStatus = const AdInitializationStatus(
      state: AdInitializationState.initializing,
    );
    _eventHub.install();
    try {
      final result = await _methodChannel.invokeMapMethod<String, dynamic>(
        'initialize',
        <String, Object?>{
          'appId': appId,
          'logEnabled': logEnabled,
          'privacy': privacy?.toMap(),
        },
      );
      if (_disposed) {
        throw StateError('PanglePlatform was disposed during initialization.');
      }
      _initializationInfo = PangleInitializationInfo.fromMap(result);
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

  /// Opens Pangle's native mediation visual debugger when linked in the host.
  Future<PangleDebuggerResult> showDebugger() async {
    if (_disposed) {
      throw StateError('PanglePlatform has been disposed.');
    }
    final result = await _methodChannel.invokeMapMethod<String, dynamic>(
      'showDebugger',
      const <String, Object?>{},
    );
    return PangleDebuggerResult.fromMap(result);
  }

  @override
  List<FullscreenAdAdapter> get fullscreenAdapters => [
    PangleFullscreenAdapter(
      type: AdType.open,
      eventHub: _eventHub,
      logger: _logger,
    ),
    PangleFullscreenAdapter(
      type: AdType.interstitial,
      eventHub: _eventHub,
      logger: _logger,
    ),
    PangleFullscreenAdapter(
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
      if (identical(_active, this)) {
        _active = null;
      }
      return;
    }
    _disposed = true;
    _initializing = null;
    _initializationInfo = null;
    _initializationStatus = const AdInitializationStatus(
      state: AdInitializationState.notStarted,
    );
    _eventHub.dispose();
    if (identical(_active, this)) {
      _active = null;
    }
  }
}

/// Handle representing one loaded Pangle ad instance isolated by [adHandle].
class PangleAdHandle {
  PangleAdHandle({
    required this.adHandle,
    required this.type,
    required this.slotId,
    this.loadedNetwork,
    this.estimatedRevenue,
    this.loadedCurrency,
  });

  final String adHandle;
  final AdType type;
  final String slotId;
  final String? loadedNetwork;
  final double? estimatedRevenue;
  final String? loadedCurrency;

  String? _latestNetwork;
  void Function(AdRawCallback callback)? onCallback;
  VoidCallback? onAdShowed;
  VoidCallback? onClosed;
  void Function()? _onDismissedComplete;
  void Function(int? code, String? message)? _onShowFailedComplete;

  bool showed = false;
  bool dismissed = false;
  bool paid = false;
  bool rewarded = false;
  bool showFailed = false;
  bool disposed = false;
  Timer? _retentionTimer;

  /// Uses the current SDK callback network when present, then falls back to
  /// the latest network already known for this ad handle.
  String? _effectiveNetwork(Object? eventNetwork) {
    final trimmed = _trimmedString(eventNetwork);
    if (trimmed != null) {
      _latestNetwork = trimmed;
    }
    return _latestNetwork ?? loadedNetwork;
  }

  void _attachShow({
    required void Function(AdRawCallback callback)? onCallback,
    required VoidCallback? onAdShowed,
    required VoidCallback? onClosed,
    required void Function() onDismissedComplete,
    required void Function(int? code, String? message) onShowFailedComplete,
  }) {
    this.onCallback = onCallback;
    this.onAdShowed = onAdShowed;
    this.onClosed = onClosed;
    _onDismissedComplete = onDismissedComplete;
    _onShowFailedComplete = onShowFailedComplete;
  }

  void _emitShowed(Object? eventNetwork) {
    if (disposed || dismissed || showFailed || showed) return;
    showed = true;
    onAdShowed?.call();
    onCallback?.call(AdShowedCallback(this, _effectiveNetwork(eventNetwork)));
  }

  void _emitClicked(Object? eventNetwork) {
    if (disposed || dismissed || showFailed) return;
    onCallback?.call(AdClickedCallback(this, _effectiveNetwork(eventNetwork)));
  }

  void _emitPaid({
    required Object? rawRevenue,
    required Object? rawCurrency,
    required Object? eventNetwork,
  }) {
    if (disposed || showFailed || paid) return;
    final valueMicros = parsePangleRevenueMicros(rawRevenue);
    final currency = _trimmedString(rawCurrency);
    if (valueMicros == null || valueMicros < 0 || currency == null) {
      return;
    }
    paid = true;
    onCallback?.call(
      AdPaidCallback(
        this,
        valueMicros,
        currency,
        _effectiveNetwork(eventNetwork),
        estimatedRevenue: estimatedRevenue,
      ),
    );
  }

  void _emitRewarded({
    required Object? rawAmount,
    required Object? rawName,
    required Object? eventNetwork,
  }) {
    if (disposed || dismissed || showFailed || rewarded) return;
    rewarded = true;
    final amount = _parseInt(rawAmount) ?? 0;
    final label = _trimmedString(rawName);
    onCallback?.call(
      AdRewardedCallback(this, amount, label, _effectiveNetwork(eventNetwork)),
    );
  }

  void _emitDismissed(Object? eventNetwork) {
    if (disposed || dismissed || showFailed) return;
    dismissed = true;
    onClosed?.call();
    onCallback?.call(AdClosedCallback(this, _effectiveNetwork(eventNetwork)));
    final complete = _onDismissedComplete;
    _onDismissedComplete = null;
    _onShowFailedComplete = null;
    complete?.call();
  }

  void _emitShowFailed({
    required int? errorCode,
    required String? errorMessage,
    required Object? eventNetwork,
  }) {
    if (disposed || showFailed || dismissed) return;
    showFailed = true;
    onCallback?.call(
      AdShowFailedCallback(
        this,
        errorCode,
        errorMessage,
        _effectiveNetwork(eventNetwork),
      ),
    );
    final complete = _onShowFailedComplete;
    _onDismissedComplete = null;
    _onShowFailedComplete = null;
    complete?.call(errorCode, errorMessage);
  }

  void _clearContext() {
    disposed = true;
    _retentionTimer?.cancel();
    _retentionTimer = null;
    onCallback = null;
    onAdShowed = null;
    onClosed = null;
    _onDismissedComplete = null;
    _onShowFailedComplete = null;
  }
}

/// Manages Pangle `MethodChannel`/`EventChannel` communication and routes
/// events strictly by `adHandle`.
class PangleEventHub {
  PangleEventHub({
    required MethodChannel methodChannel,
    required EventChannel eventChannel,
    required this.lateRevenueRetention,
    AppLogger? logger,
  }) : _methodChannel = methodChannel,
       _eventChannel = eventChannel,
       _logger = logger ?? log;

  final MethodChannel _methodChannel;
  final EventChannel _eventChannel;
  final Duration lateRevenueRetention;
  final AppLogger _logger;

  final Map<String, PangleAdHandle> _handles = {};
  StreamSubscription<dynamic>? _subscription;
  int _nextHandleSequence = 0;
  bool _disposed = false;

  bool get isDisposed => _disposed;

  /// Whether [adHandle] still has an active or retained routing context.
  @visibleForTesting
  bool hasHandle(String adHandle) => _handles.containsKey(adHandle);

  String nextHandleId(AdType type) =>
      'pangle_${type.name}_${++_nextHandleSequence}';

  void install() {
    if (_disposed || _subscription != null) return;
    _subscription = _eventChannel.receiveBroadcastStream().listen(
      _onEvent,
      onError: (Object error, StackTrace stackTrace) {
        _logger.v('[pangle] event stream error: $error');
      },
    );
  }

  Future<Map<String, dynamic>?> invokeLoadAd({
    required String adHandle,
    required AdType type,
    required String slotId,
    required Duration timeout,
  }) {
    return _methodChannel.invokeMapMethod<String, dynamic>(
      'loadAd',
      <String, Object?>{
        'adHandle': adHandle,
        'adType': type.name,
        'slotId': slotId,
        'timeoutMs': timeout.inMilliseconds,
      },
    );
  }

  Future<bool> isReady(String adHandle) async {
    final ready = await _methodChannel.invokeMethod<bool>(
      'isReady',
      <String, Object?>{'adHandle': adHandle},
    );
    return ready == true;
  }

  Future<bool> showAd(String adHandle, AdType type) async {
    final started = await _methodChannel.invokeMethod<bool>(
      'showAd',
      <String, Object?>{'adHandle': adHandle, 'adType': type.name},
    );
    return started == true;
  }

  void register(PangleAdHandle handle) {
    if (_disposed || handle.disposed) return;
    _handles[handle.adHandle] = handle;
  }

  void disposeHandleById(String adHandle) {
    final handle = _handles.remove(adHandle);
    handle?._clearContext();
    if (!_disposed) {
      unawaited(
        _methodChannel
            .invokeMethod<void>('disposeAd', <String, Object?>{
              'adHandle': adHandle,
            })
            .catchError((_) {}),
      );
    }
  }

  void disposeHandle(PangleAdHandle handle) {
    if (handle.disposed && !_handles.containsKey(handle.adHandle)) return;
    disposeHandleById(handle.adHandle);
  }

  void _retainForLateRevenue(PangleAdHandle handle) {
    if (_disposed || handle.disposed) return;
    if (lateRevenueRetention <= Duration.zero) {
      disposeHandle(handle);
      return;
    }
    handle._retentionTimer?.cancel();
    handle._retentionTimer = Timer(lateRevenueRetention, () {
      if (identical(_handles[handle.adHandle], handle)) {
        disposeHandle(handle);
      }
    });
  }

  void _onEvent(dynamic rawEvent) {
    if (_disposed || rawEvent is! Map) return;
    final adHandle = _trimmedString(rawEvent['adHandle']);
    final eventName = _trimmedString(rawEvent['event']);
    if (adHandle == null || eventName == null) return;

    final handle = _handles[adHandle];
    if (handle == null || handle.disposed) return;

    switch (eventName) {
      case 'showed':
        handle._emitShowed(rawEvent['network']);
        break;
      case 'clicked':
        handle._emitClicked(rawEvent['network']);
        break;
      case 'paid':
        handle._emitPaid(
          rawRevenue: rawEvent['revenue'],
          rawCurrency: rawEvent['currency'],
          eventNetwork: rawEvent['network'],
        );
        break;
      case 'rewarded':
        handle._emitRewarded(
          rawAmount: rawEvent['rewardAmount'],
          rawName: rawEvent['rewardName'],
          eventNetwork: rawEvent['network'],
        );
        break;
      case 'rewardFailed':
        _logger.v(
          '[pangle] rewardFailed handle=$adHandle '
          'code=${rawEvent['errorCode']} msg=${rawEvent['errorMessage']}',
        );
        break;
      case 'dismissed':
        final wasDismissed = handle.dismissed || handle.showFailed;
        handle._emitDismissed(rawEvent['network']);
        if (!wasDismissed) {
          _retainForLateRevenue(handle);
        }
        break;
      case 'showFailed':
        handle._emitShowFailed(
          errorCode: _parseInt(rawEvent['errorCode']),
          errorMessage: _trimmedString(rawEvent['errorMessage']),
          eventNetwork: rawEvent['network'],
        );
        disposeHandle(handle);
        break;
      default:
        break;
    }
  }

  void dispose() {
    if (_disposed) return;
    _disposed = true;
    unawaited(_subscription?.cancel());
    _subscription = null;

    final handles = List<PangleAdHandle>.of(_handles.values);
    _handles.clear();
    for (final handle in handles) {
      final failComplete = handle._onShowFailedComplete;
      handle._clearContext();
      failComplete?.call(null, 'PanglePlatform disposed');
    }

    unawaited(
      _methodChannel
          .invokeMethod<void>('disposeAll', const <String, Object?>{})
          .catchError((_) {}),
    );
  }
}

/// Fullscreen adapter for Pangle `open`, `interstitial`, and `rewarded` ads.
class PangleFullscreenAdapter implements FullscreenAdAdapter {
  PangleFullscreenAdapter({
    required this.type,
    required PangleEventHub eventHub,
    AppLogger? logger,
  }) : _eventHub = eventHub,
       _logger = logger ?? log;

  @override
  final AdType type;

  final PangleEventHub _eventHub;
  final AppLogger _logger;

  @override
  AdSource get source => AdSource.pangle;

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
    final slotId = unit.id.trim();
    if (slotId.isEmpty) {
      return AdLoadResult.failure(
        type: type,
        adUnitId: unit.id,
        error: ArgumentError.value(
          unit.id,
          'unit.id',
          'Pangle slotId must not be empty',
        ),
      );
    }
    if (_eventHub.isDisposed) {
      return AdLoadResult.failure(
        type: type,
        adUnitId: unit.id,
        error: StateError('PanglePlatform has been disposed'),
      );
    }
    if (cancellationToken?.isCancelled ?? false) {
      return AdLoadResult.failure(
        type: type,
        adUnitId: unit.id,
        error: 'cancelled',
      );
    }

    final adHandle = _eventHub.nextHandleId(type);
    final completer = Completer<AdLoadResult<Object>>();
    var timedOut = false;
    var cancelled = false;

    final timer = Timer(timeout, () {
      if (!completer.isCompleted) {
        timedOut = true;
        _logger.v(
          '❌ [adapter_load] timeout: source=${source.name} type=${type.name} '
          'id=$slotId timeout=${timeout.inSeconds}s',
        );
        completer.complete(
          AdLoadResult.failure(
            type: type,
            adUnitId: unit.id,
            error: TimeoutException('${type.name} ad load timeout'),
          ),
        );
      }
    });

    final removeCancellationListener = cancellationToken?.addListener(() {
      if (!completer.isCompleted) {
        cancelled = true;
        completer.complete(
          AdLoadResult.failure(
            type: type,
            adUnitId: unit.id,
            error: 'cancelled',
          ),
        );
      }
    });

    unawaited(
      _eventHub
          .invokeLoadAd(
            adHandle: adHandle,
            type: type,
            slotId: slotId,
            timeout: timeout,
          )
          .then(
            (payload) {
              final hardCancelled =
                  cancelled ||
                  (cancellationToken?.isCancelled ?? false) ||
                  _eventHub.isDisposed;
              if (hardCancelled) {
                _eventHub.disposeHandleById(adHandle);
                if (!completer.isCompleted) {
                  completer.complete(
                    AdLoadResult.failure(
                      type: type,
                      adUnitId: unit.id,
                      error: 'cancelled',
                    ),
                  );
                }
                return;
              }

              final network = _trimmedString(payload?['network']);
              final estimatedMicros = parsePangleRevenueMicros(
                payload?['revenue'],
              );
              final currency = _trimmedString(payload?['currency']);

              final handle = PangleAdHandle(
                adHandle: adHandle,
                type: type,
                slotId: slotId,
                loadedNetwork: network,
                estimatedRevenue: estimatedMicros,
                loadedCurrency: currency,
              )..onCallback = onCallback;

              if (timedOut || completer.isCompleted) {
                if (onLateAdLoaded != null) {
                  _eventHub.register(handle);
                  onLateAdLoaded(handle, type, unit.id);
                } else {
                  _eventHub.disposeHandleById(adHandle);
                }
                return;
              }

              _eventHub.register(handle);
              completer.complete(
                AdLoadResult.success(
                  ad: handle,
                  type: type,
                  adUnitId: unit.id,
                  network: network,
                  estimatedRevenue: estimatedMicros,
                ),
              );
            },
            onError: (Object error, StackTrace stackTrace) {
              _logger.v(
                '❌ [adapter_load] failed: source=${source.name} '
                'type=${type.name} id=$slotId error=$error',
              );
              if (!completer.isCompleted) {
                completer.complete(
                  AdLoadResult.failure(
                    type: type,
                    adUnitId: unit.id,
                    error: error,
                  ),
                );
              }
            },
          ),
    );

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
    if (ad is! PangleAdHandle ||
        ad.disposed ||
        ad.type != type ||
        _eventHub.isDisposed) {
      return AdShowResult.failure(
        error: StateError('Invalid or disposed Pangle fullscreen handle'),
        errorReason: 'invalid_pangle_fullscreen_handle',
      );
    }

    final handle = ad;
    try {
      final ready = await _eventHub.isReady(handle.adHandle);
      if (!ready) {
        const message = 'Pangle ad is not ready';
        handle.onCallback = onCallback;
        handle._emitShowFailed(
          errorCode: null,
          errorMessage: message,
          eventNetwork: null,
        );
        _eventHub.disposeHandle(handle);
        return AdShowResult.failure(
          error: StateError(message),
          errorReason: 'ad_not_ready',
        );
      }
    } catch (error) {
      handle.onCallback = onCallback;
      final reason = error is PlatformException
          ? (error.message ?? error.code)
          : error.toString();
      handle._emitShowFailed(
        errorCode: null,
        errorMessage: reason,
        eventNetwork: null,
      );
      _eventHub.disposeHandle(handle);
      return AdShowResult.failure(error: error, errorReason: reason);
    }

    final completer = Completer<AdShowResult>();

    handle._attachShow(
      onCallback: onCallback,
      onAdShowed: onAdShowed,
      onClosed: onClosed,
      onDismissedComplete: () {
        if (!completer.isCompleted) {
          completer.complete(AdShowResult.success());
        }
      },
      onShowFailedComplete: (code, message) {
        if (!completer.isCompleted) {
          final reason = message ?? 'show_failed';
          completer.complete(
            AdShowResult.failure(
              error: PangleAdError(reason, code: code),
              errorReason: reason,
            ),
          );
        }
      },
    );
    _eventHub.register(handle);

    try {
      final started = await _eventHub.showAd(handle.adHandle, type);
      if (!started && !completer.isCompleted) {
        const message = 'Pangle showAd returned false';
        handle._emitShowFailed(
          errorCode: null,
          errorMessage: message,
          eventNetwork: null,
        );
        _eventHub.disposeHandle(handle);
      }
    } catch (error) {
      if (!completer.isCompleted) {
        final reason = error is PlatformException
            ? (error.message ?? error.code)
            : error.toString();
        handle._emitShowFailed(
          errorCode: null,
          errorMessage: reason,
          eventNetwork: null,
        );
        _eventHub.disposeHandle(handle);
      }
    }

    return completer.future;
  }

  @override
  void dispose(Object ad) {
    if (ad is PangleAdHandle) {
      _eventHub.disposeHandle(ad);
    }
  }
}
