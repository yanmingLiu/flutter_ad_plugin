/// AdMob（google_mobile_ads）聚合平台适配器导出入口。
library;

export 'package:flutter_ad_core/flutter_ad_core.dart';

export 'src/admob_fullscreen_adapters.dart'
    show
        AdmobInterstitialAdapter,
        AdmobOpenAdapter,
        AdmobRewardedAdapter,
        AdmobRewardedInterstitialAdapter;
export 'src/admob_inline_adapters.dart'
    show AdmobBannerAdapter, AdmobNativeAdapter;
export 'src/admob_platform.dart' show AdmobPlatform;
export 'src/native_ad_view.dart' show NativeAdView;
