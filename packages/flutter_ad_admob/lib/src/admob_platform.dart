import 'package:flutter/widgets.dart';
import 'package:flutter_ad_core/flutter_ad_core.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';

import 'admob_fullscreen_adapters.dart';
import 'admob_inline_adapters.dart';
import 'native_ad_view.dart';

/// 从 AdMob 广告响应中提取实际填充的三方广告网络名称。
String? admobNetworkName(Ad ad) =>
    ad.responseInfo?.loadedAdapterResponseInfo?.adSourceName;

/// AdMob 平台装配单元，统一完成 SDK 初始化、测试设备配置与适配器注册。
class AdmobPlatform implements AdPlatform {
  /// 创建 AdMob 平台实例；可选传入 [testDeviceIds] 与日志实例 [logger]。
  AdmobPlatform({this.testDeviceIds = const [], AppLogger? logger})
    : _logger = logger ?? log;

  /// Google Mobile Ads 测试设备 ID 列表。
  final List<String> testDeviceIds;

  final AppLogger _logger;

  @override
  AdSource get source => AdSource.admob;

  @override
  Future<void> init() async {
    final mobileAds = MobileAds.instance;
    final configuredIds = testDeviceIds
        .map((id) => id.trim())
        .where((id) => id.isNotEmpty)
        .toSet();
    if (configuredIds.isNotEmpty) {
      // 保留宿主可能已经设置的儿童/年龄/分级限制，仅增量合并测试设备 ID。
      final current = await mobileAds.getRequestConfiguration();
      await mobileAds.updateRequestConfiguration(
        RequestConfiguration(
          maxAdContentRating: current.maxAdContentRating,
          // ignore: deprecated_member_use
          tagForChildDirectedTreatment: current.tagForChildDirectedTreatment,
          // ignore: deprecated_member_use
          tagForUnderAgeOfConsent: current.tagForUnderAgeOfConsent,
          ageRestrictedTreatment: current.ageRestrictedTreatment,
          testDeviceIds: {...?current.testDeviceIds, ...configuredIds}.toList(),
        ),
      );
    }

    final status = await mobileAds.initialize();
    for (final entry in status.adapterStatuses.entries) {
      _logger.d(
        '[admob] adapter=${entry.key} state=${entry.value.state.name} '
        'latency=${entry.value.latency}s description=${entry.value.description}',
      );
    }
  }

  /// 打开 Google Mobile Ads 官方 Ad Inspector 调试面板。
  void openAdInspector({void Function(String message)? onError}) {
    MobileAds.instance.openAdInspector((error) {
      if (error != null) {
        final message =
            'code=${error.code} domain=${error.domain} '
            'message=${error.message}';
        _logger.e('[admob] inspector closed with error $message');
        onError?.call(message);
      }
    });
  }

  @override
  List<FullscreenAdAdapter> get fullscreenAdapters => [
    AdmobOpenAdapter(logger: _logger),
    AdmobInterstitialAdapter(logger: _logger),
    AdmobRewardedAdapter(logger: _logger),
    AdmobRewardedInterstitialAdapter(logger: _logger),
  ];

  @override
  List<InlineAdAdapter> get inlineAdapters => [
    AdmobNativeAdapter(logger: _logger),
    AdmobBannerAdapter(logger: _logger),
  ];

  @override
  Widget? bannerWidget(Object ad) {
    if (ad is BannerAd) {
      return SizedBox(
        width: ad.size.width.toDouble(),
        height: ad.size.height.toDouble(),
        child: AdWidget(ad: ad),
      );
    }
    return null;
  }

  @override
  Widget? nativeWidget(Object ad, {double height = 280, bool expand = false}) {
    if (ad is NativeAd) {
      return NativeAdView(ad: ad, height: height, expand: expand);
    }
    return null;
  }

  @override
  void dispose() {}
}
