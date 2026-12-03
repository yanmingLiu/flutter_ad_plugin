/// Pangle Mediation（Ads-Global-M / pag-sdk-m）聚合平台适配器库。
library;

import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_ad_core/flutter_ad_core.dart';

import 'src/ad_callbacks.dart';
import 'src/configuration.dart';
import 'src/fullscreen_adapter.dart';

export 'package:flutter_ad_core/flutter_ad_core.dart';

export 'src/ad_callbacks.dart' show PangleAdHandle, PangleEventHub;
export 'src/ad_metadata.dart' show parsePangleRevenueMicros;
export 'src/configuration.dart'
    show
        PangleAdError,
        PangleDebuggerResult,
        PangleInitializationInfo,
        PanglePrivacyConfig,
        pangleEventChannelName,
        pangleMethodChannelName;
export 'src/fullscreen_adapter.dart' show PangleFullscreenAdapter;

/// Pangle Mediation 平台装配单元。
///
/// 原生通道在进程内全局注册，同一进程仅允许存在一个活跃的 [PanglePlatform]。
class PanglePlatform implements AdPlatform {
  /// 创建 Pangle 平台实例。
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

  /// Pangle 应用 ID。
  final String appId;

  /// 是否启用 Pangle 原生调试日志。
  final bool logEnabled;

  /// 可选隐私合规设置。
  final PanglePrivacyConfig? privacy;

  /// 展示关闭后保留句柄用于接收迟到收益事件的时间窗口。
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

  /// 最近一次 SDK 初始化状态快照。
  AdInitializationStatus get initializationStatus => _initializationStatus;

  /// 最近一次成功初始化返回的原生版本与聚合状态信息。
  PangleInitializationInfo? get initializationInfo => _initializationInfo;

  @override
  AdSource get source => AdSource.pangle;

  /// 初始化 Pangle Mediation SDK（失败时允许后续重调用 [init] 重试）。
  @override
  Future<void> init() async {
    if (_disposed) {
      throw StateError(
        'PanglePlatform has been disposed and cannot be reused.',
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

  /// 打开 Pangle 原生 Mediation Test Suite 调试面板（需宿主已链接对应测试依赖）。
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
      if (identical(_active, this)) _active = null;
      return;
    }
    _disposed = true;
    _initializing = null;
    _initializationInfo = null;
    _initializationStatus = const AdInitializationStatus(
      state: AdInitializationState.notStarted,
    );
    _eventHub.dispose();
    if (identical(_active, this)) _active = null;
  }
}
