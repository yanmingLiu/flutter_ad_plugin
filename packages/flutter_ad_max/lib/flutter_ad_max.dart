/// AppLovin MAX 聚合平台适配器库。
library;

import 'package:applovin_max/applovin_max.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_ad_core/flutter_ad_core.dart';

import 'src/ad_callbacks.dart';
import 'src/ad_views.dart';
import 'src/adapters.dart';

export 'package:flutter_ad_core/flutter_ad_core.dart';

export 'src/ad_callbacks.dart'
    show
        MaxAdCallback,
        MaxBannerHandle,
        MaxEventHub,
        MaxFullscreenHandle,
        MaxFullscreenOptions,
        MaxInlineOptions,
        MaxNativeHandle,
        MaxRequestRegistry;
export 'src/ad_views.dart' show MaxBannerView, MaxNativeView;
export 'src/adapters.dart'
    show MaxBannerAdapter, MaxFullscreenAdapter, MaxNativeAdapter;

/// AppLovin MAX 平台装配单元。
///
/// MAX 在原生侧使用进程级全局监听，同一进程内仅允许存在一个活跃的 [MaxPlatform]。
class MaxPlatform implements AdPlatform {
  /// 创建 MAX 平台实例。
  MaxPlatform({
    required this.sdkKey,
    this.testDeviceAdvertisingIds = const [],
    AppLogger? logger,
  }) : _logger = logger ?? log {
    if (sdkKey.trim().isEmpty) {
      throw ArgumentError.value(sdkKey, 'sdkKey', 'MAX SDK key is required');
    }
    if (_active != null) {
      throw StateError(
        'Only one live MaxPlatform is supported per process because the MAX '
        'SDK exposes process-global listeners.',
      );
    }

    _active = this;
    _eventHub = MaxEventHub(logger: _logger);
  }

  static MaxPlatform? _active;

  /// AppLovin MAX SDK Key。
  final String sdkKey;

  /// 测试设备广告 ID 列表。
  final List<String> testDeviceAdvertisingIds;

  final AppLogger _logger;
  late final MaxEventHub _eventHub;

  @override
  AdSource get source => AdSource.max;

  /// 打开 AppLovin MAX 官方 Mediation Debugger 调试面板。
  Future<void> showMediationDebugger() {
    return const MethodChannel(
      'applovin_max',
    ).invokeMethod<void>('showMediationDebugger');
  }

  /// 在确认原生广告已离开屏幕但迟未收到关闭回调时，主动恢复宿主展示会话。
  ///
  /// 广告单元归属仍将保留至原生下发最终终止回调后再彻底释放。
  bool recoverDismissedShow({required AdType type, required String adUnitId}) =>
      _eventHub.recoverDismissedShow(type, adUnitId);

  @override
  Future<void> init() async {
    final testDeviceIds = testDeviceAdvertisingIds
        .map((id) => id.trim())
        .where((id) => id.isNotEmpty)
        .toList(growable: false);
    if (testDeviceIds.isNotEmpty) {
      AppLovinMAX.setTestDeviceAdvertisingIds(testDeviceIds);
    }
    final configuration = await AppLovinMAX.initialize(sdkKey);
    if (configuration == null) {
      throw StateError('MAX initialization returned no configuration');
    }
    _eventHub.install();
  }

  @override
  List<FullscreenAdAdapter> get fullscreenAdapters => [
    MaxFullscreenAdapter(
      type: AdType.open,
      eventHub: _eventHub,
      logger: _logger,
    ),
    MaxFullscreenAdapter(
      type: AdType.interstitial,
      eventHub: _eventHub,
      logger: _logger,
    ),
    MaxFullscreenAdapter(
      type: AdType.rewarded,
      eventHub: _eventHub,
      logger: _logger,
    ),
  ];

  @override
  List<InlineAdAdapter> get inlineAdapters => [
    MaxBannerAdapter(eventHub: _eventHub, logger: _logger),
    MaxNativeAdapter(logger: _logger),
  ];

  @override
  Widget? bannerWidget(Object ad) =>
      ad is MaxBannerHandle ? MaxBannerView(handle: ad) : null;

  @override
  Widget? nativeWidget(Object ad, {double height = 280, bool expand = false}) =>
      ad is MaxNativeHandle
      ? MaxNativeView(handle: ad, height: height, expand: expand)
      : null;

  @override
  void dispose() {
    _eventHub.dispose();
    if (identical(_active, this)) {
      _active = null;
    }
  }
}
