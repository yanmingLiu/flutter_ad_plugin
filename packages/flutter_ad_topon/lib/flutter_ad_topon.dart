/// TopOn（secmtp_sdk）聚合平台适配器库。
library;

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_ad_core/flutter_ad_core.dart';
import 'package:secmtp_sdk/at_index.dart';

import 'src/ad_callbacks.dart';
import 'src/ad_views.dart';
import 'src/adapters.dart';

export 'package:flutter_ad_core/flutter_ad_core.dart';

export 'src/ad_callbacks.dart'
    show
        TopOnAdCallback,
        TopOnAdError,
        TopOnBannerHandle,
        TopOnCallbackHandle,
        TopOnEventHub,
        TopOnFullscreenHandle,
        TopOnInlineHandle,
        TopOnNativeHandle,
        topOnPaidCallback;
export 'src/ad_views.dart' show TopOnBannerView, TopOnNativeView;
export 'src/adapters.dart'
    show TopOnBannerAdapter, TopOnFullscreenAdapter, TopOnNativeAdapter;
export 'src/options.dart'
    show
        TopOnBannerOptions,
        TopOnFullscreenOptions,
        TopOnNativeOptions,
        topOnExtraMap;

/// TopOn 平台装配单元。
///
/// TopOn 在进程内注册全局事件流处理，因此同一进程仅允许存在一个活跃的 [TopOnPlatform]。
class TopOnPlatform implements AdPlatform {
  /// 创建 TopOn 平台实例。
  TopOnPlatform({
    required this.appId,
    required this.appKey,
    this.debugKey,
    this.logEnabled = false,
    AppLogger? logger,
  }) : _logger = logger ?? log {
    if (appId.trim().isEmpty) {
      throw ArgumentError.value(appId, 'appId', 'TopOn app id is required');
    }
    if (appKey.trim().isEmpty) {
      throw ArgumentError.value(appKey, 'appKey', 'TopOn app key is required');
    }
    if (_active != null) {
      throw StateError(
        'Only one live TopOnPlatform is supported per process because '
        'secmtp_sdk installs a process-global MethodChannel handler.',
      );
    }

    _active = this;
    _eventHub = TopOnEventHub(logger: _logger);
  }

  static TopOnPlatform? _active;
  static const _debuggerChannel = MethodChannel('flutter_ad_topon/debugger');

  /// TopOn 应用 ID。
  final String appId;

  /// TopOn 应用 Key。
  final String appKey;

  /// TopOn 后台调试套件 Key（调用 [showDebugger] 时必填）。
  final String? debugKey;

  /// 是否开启 TopOn 原生 SDK 日志开关。
  final bool logEnabled;

  final AppLogger _logger;
  late final TopOnEventHub _eventHub;

  /// 打开 TopOn 官方 Debugger UI 调试面板。
  Future<void> showDebugger() {
    final key = debugKey?.trim();
    if (key == null || key.isEmpty) {
      throw StateError('TopOn debugKey is required to open the Debugger UI.');
    }
    return _debuggerChannel.invokeMethod<void>('open', key);
  }

  /// 在确认广告已退场但原生关闭回调迟到时，主动恢复宿主展示会话。
  bool recoverDismissedShow(String placementId) =>
      _eventHub.recoverDismissedShow(placementId);

  @override
  AdSource get source => AdSource.topon;

  @override
  Future<void> init() async {
    _eventHub.install();
    final configureLogging = ATInitManger.setLogEnabled(logEnabled: logEnabled);
    if (defaultTargetPlatform == TargetPlatform.android) {
      // secmtp_sdk 1.0.18 在 Android 端设置日志开关后不会回传 MethodChannel 响应。
      unawaited(
        configureLogging.then<void>(
          (_) {},
          onError: (Object error, StackTrace stackTrace) {
            _logger.v('[topon] Failed to set SDK logging: $error');
          },
        ),
      );
    } else {
      await configureLogging;
    }
    final result = await ATInitManger.initSDK(
      appidStr: appId,
      appidkeyStr: appKey,
    );
    // Android 成功初始化返回空字符串；iOS 返回 'succeed' 或具体错误信息。
    if (result.isNotEmpty && result != 'succeed') {
      throw StateError('TopOn initialization failed: $result');
    }
  }

  @override
  List<FullscreenAdAdapter> get fullscreenAdapters => [
    TopOnFullscreenAdapter(
      type: AdType.open,
      eventHub: _eventHub,
      logger: _logger,
    ),
    TopOnFullscreenAdapter(
      type: AdType.interstitial,
      eventHub: _eventHub,
      logger: _logger,
    ),
    TopOnFullscreenAdapter(
      type: AdType.rewarded,
      eventHub: _eventHub,
      logger: _logger,
    ),
  ];

  @override
  List<InlineAdAdapter> get inlineAdapters => [
    TopOnBannerAdapter(eventHub: _eventHub, logger: _logger),
    TopOnNativeAdapter(eventHub: _eventHub, logger: _logger),
  ];

  @override
  Widget? bannerWidget(Object ad) =>
      ad is TopOnBannerHandle ? TopOnBannerView(handle: ad) : null;

  @override
  Widget? nativeWidget(Object ad, {double height = 280, bool expand = false}) =>
      ad is TopOnNativeHandle
      ? TopOnNativeView(handle: ad, height: height, expand: expand)
      : null;

  @override
  void dispose() {
    _eventHub.dispose();
    if (identical(_active, this)) _active = null;
  }
}
