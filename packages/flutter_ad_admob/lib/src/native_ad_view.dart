import 'package:flutter/widgets.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';

/// AdMob 原生广告渲染组件。
class NativeAdView extends StatelessWidget {
  /// 创建原生广告视图。
  const NativeAdView({
    super.key,
    required this.ad,
    this.height = 280,
    this.expand = false,
  });

  /// 底层原生广告实例。
  final Object ad;

  /// 非全屏模式下的固定高度。
  final double? height;

  /// 是否铺满父容器（通常用于全屏原生展示）。
  final bool expand;

  @override
  Widget build(BuildContext context) {
    if (ad is NativeAd) {
      final adWidget = AdWidget(ad: ad as NativeAd);
      if (expand) {
        return SizedBox.expand(child: adWidget);
      }
      return SizedBox(height: height, child: adWidget);
    }
    return const SizedBox.shrink();
  }
}
