import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_ad_admob/flutter_ad_admob.dart' show AdmobPlatform;
import 'package:flutter_ad_cloudx/flutter_ad_cloudx.dart' show CloudXPlatform;
import 'package:flutter_ad_core/flutter_ad_core.dart';
import 'package:flutter_ad_core/platform.dart'
    show FullscreenAdAdapter, InlineAdAdapter;
import 'package:flutter_ad_max/flutter_ad_max.dart' show MaxPlatform;
import 'package:flutter_ad_pangle/flutter_ad_pangle.dart' show PanglePlatform;
import 'package:flutter_ad_topon/flutter_ad_topon.dart' show TopOnPlatform;

import 'platform_test_config.dart';

class DemoPlatforms {
  final _platforms = <AdTestPlatform, AdPlatform>{};
  final _initializations = <AdTestPlatform, Future<AdPlatform>>{};

  Future<AdPlatform> initialize(AdTestPlatform source) {
    return _initializations.putIfAbsent(source, () async {
      try {
        final platform = _platforms.putIfAbsent(
          source,
          () => _create(platformTestConfig(source)),
        );
        await platform.init();
        return platform;
      } catch (_) {
        // Let putIfAbsent store the future before removing a synchronous failure.
        await Future<void>.value();
        unawaited(_initializations.remove(source));
        rethrow;
      }
    });
  }

  static AdPlatform _create(PlatformTestConfig config) =>
      switch (config.platform) {
        AdTestPlatform.admob => AdmobPlatform(
          testDeviceIds: config.testDeviceAdvertisingIds,
        ),
        AdTestPlatform.max => MaxPlatform(
          sdkKey: config.sdkKey,
          testDeviceAdvertisingIds: config.testDeviceAdvertisingIds,
        ),
        AdTestPlatform.topon => TopOnPlatform(
          appId: config.appId,
          appKey: config.appKey,
          debugKey: config.debugKey,
        ),
        AdTestPlatform.pangle => PanglePlatform(
          appId: config.appId,
          logEnabled: true,
        ),
        AdTestPlatform.cloudx => CloudXPlatform(
          appKey: config.appKey,
          logEnabled: true,
        ),
      };

  Future<void> openDebugger(
    AdTestPlatform source, {
    required void Function(String) onAdMobError,
  }) async {
    if (source == AdTestPlatform.topon && !kDebugMode) {
      throw StateError('TopOn Debugger UI 需要 Debug 构建');
    }
    final platform = await initialize(source);
    switch (platform) {
      case AdmobPlatform admob:
        admob.openAdInspector(onError: onAdMobError);
      case MaxPlatform max:
        await max.showMediationDebugger();
      case TopOnPlatform topon:
        await topon.showDebugger();
      case PanglePlatform pangle:
        final result = await pangle.showDebugger();
        final message = result.message;
        if (defaultTargetPlatform == TargetPlatform.iOS &&
            message == 'PAGMVisualDebug not linked') {
          throw StateError(
            '当前 iOS 构建缺少 Pangle 调试套件。请在 example/ios 执行 '
            'ENABLE_PANGLE_TEST_SUITE=1 pod install，再带同一环境变量重新运行 Demo。',
          );
        }
        if (!result.supported || message != null) {
          throw StateError(message ?? 'Pangle 调试套件不可用');
        }
      case CloudXPlatform cloudx:
        if (!await cloudx.showDebugger()) {
          throw StateError('CloudX Mediation Debugger 不可用');
        }
    }
  }
}

/// Each test engine owns its ad caches. The demo owns the initialized SDKs and
/// their callback listeners for the lifetime of the app.
class DemoPlatformView extends AdPlatform {
  DemoPlatformView(this.platform);

  final AdPlatform platform;

  @override
  AdSource get source => platform.source;

  @override
  Future<void> init() async {}

  @override
  List<FullscreenAdAdapter> get fullscreenAdapters =>
      platform.fullscreenAdapters;

  @override
  List<InlineAdAdapter> get inlineAdapters => platform.inlineAdapters;

  @override
  Widget? bannerWidget(Object ad) => platform.bannerWidget(ad);

  @override
  Widget? nativeWidget(Object ad, {double height = 280, bool expand = false}) =>
      platform.nativeWidget(ad, height: height, expand: expand);
}
