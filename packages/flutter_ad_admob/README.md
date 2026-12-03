# flutter_ad_admob

基于 `google_mobile_ads` 的 AdMob 聚合平台适配器。

## 支持能力

- **支持广告类型**：`open`、`interstitial`、`rewarded`、`rewarded_interstitial`、`native`、`double_native`、`banner`，以及 AdMob Ad Inspector 调试入口。
- **Google UMP 合规支持**：内置 `AdmobConsent` 轻量封装，支持与 `AdPlugin.init()` / `preload()` / `show()` **并发执行**，通过响应式 `privacyOptionsRequired` 在受管制地区（如欧盟）展示「查看隐私协议」按钮并调用 `showPrivacyOptionsForm()`（也保留 `isShowingForm`、`canRequestAds()` 与 `onCanRequestAds` 供按需选用），以及测试重置 `reset()`。
- **公开 API 收口**：主入口 `package:flutter_ad_admob/flutter_ad_admob.dart` 自动重导出 `flutter_ad_core`，本包仅额外公开 `AdmobPlatform`、`NativeAdView`、`AdmobConsent`、`AdmobConsentDebugGeography`、`AdmobConsentError`、`AdmobConsentResult`。

## 最小依赖示例

```yaml
dependencies:
  flutter_ad_admob:
    git:
      url: https://github.com/yanmingLiu/flutter_ad_plugin.git
      path: packages/flutter_ad_admob
      ref: v0.4.0
```

完整架构、JSON 配置、5×13 聚合配置及旧版升级指引，请参考 [README.md](../../README.md)、[AI_INTEGRATION_GUIDE.md](../../AI_INTEGRATION_GUIDE.md) 与 [MIGRATION.md](../../MIGRATION.md)。
