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

part 'src/configuration.dart';
part 'src/ad_metadata.dart';
part 'src/ad_callbacks.dart';
part 'src/fullscreen_adapter.dart';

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
      throw StateError(
        'PanglePlatform has been disposed and cannot be reused.',
      );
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
