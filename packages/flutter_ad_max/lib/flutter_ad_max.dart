/// AppLovin MAX 平台实现。
///
/// 一个平台一个文件：SDK 初始化、广告适配器和 widget 渲染都在这里，
/// 宿主只需要注册对应的 Platform 对象。
library;

import 'dart:async';

import 'package:applovin_max/applovin_max.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import 'package:flutter_ad_core/models.dart';
import 'package:flutter_ad_core/platform.dart';

export 'package:flutter_ad_core/flutter_ad_core.dart';

part 'src/ad_callbacks.dart';
part 'src/adapters.dart';
part 'src/ad_views.dart';

/// AppLovin MAX platform bundle.
///
/// MAX uses process-global listeners for fullscreen and preloaded widget ads.
/// Only one live [MaxPlatform] may therefore exist in a process. Constructing
/// a second live instance fails fast instead of silently stealing callbacks.
class MaxPlatform implements AdPlatform {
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

  final String sdkKey;
  final List<String> testDeviceAdvertisingIds;
  final AppLogger _logger;
  late final MaxEventHub _eventHub;

  @override
  AdSource get source => AdSource.max;

  /// Opens the AppLovin MAX Mediation Debugger.
  Future<void> showMediationDebugger() {
    // The upstream Dart wrapper discards the Future from this native method.
    return const MethodChannel(
      'applovin_max',
    ).invokeMethod<void>('showMediationDebugger');
  }

  /// Releases the host show session after confirming the MAX ad is closed.
  ///
  /// The unit remains reserved until the SDK sends its terminal callback.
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
  Widget? bannerWidget(Object ad) {
    return ad is MaxBannerHandle ? MaxBannerView(handle: ad) : null;
  }

  @override
  Widget? nativeWidget(Object ad, {double height = 280, bool expand = false}) {
    return ad is MaxNativeHandle
        ? MaxNativeView(handle: ad, height: height, expand: expand)
        : null;
  }

  @override
  void dispose() {
    _eventHub.dispose();
    if (identical(_active, this)) {
      _active = null;
    }
  }
}
