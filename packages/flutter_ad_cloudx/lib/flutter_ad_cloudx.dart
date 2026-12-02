/// CloudX (official `cloudx_flutter` SDK) platform implementation for
/// `flutter_ad_core`.
///
/// Supports CloudX interstitial and rewarded ads only. The package wraps the
/// process-global CloudX listeners into the core's per-placement load/cache
/// lifecycle.
library;

import 'dart:async';

import 'package:cloudx_flutter/cloudx.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_ad_core/models.dart';
import 'package:flutter_ad_core/platform.dart';

export 'package:flutter_ad_core/flutter_ad_core.dart';

part 'src/configuration.dart';
part 'src/gateway.dart';
part 'src/ad_callbacks.dart';
part 'src/fullscreen_adapter.dart';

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
