# flutter_ad_topon

基于 `secmtp_sdk` 的 TopOn 聚合平台适配器，内置 Android Kotlin + iOS Swift Debug UI 原生桥接。

## 支持能力

- **支持广告类型**：`open`、`interstitial`、`rewarded`、`native`、`double_native`、`banner`，以及 TopOn Debugger UI 调试入口（iOS 可通过 `ENABLE_TOPON_DEBUG_UI=1` 按需开启）。
- **公开 API 收口**：主入口 `package:flutter_ad_topon/flutter_ad_topon.dart` 自动重导出 `flutter_ad_core`，本包仅额外公开 `TopOnPlatform` 与 `TopOnAdError`。

## 最小依赖示例

```yaml
dependencies:
  flutter_ad_topon:
    git:
      url: https://github.com/yanmingLiu/flutter_ad_plugin.git
      path: packages/flutter_ad_topon
      ref: v0.4.3
```

完整架构、JSON 配置、5×13 聚合配置及旧版升级指引，请参考 [README.md](../../README.md)、[AI_INTEGRATION_GUIDE.md](../../AI_INTEGRATION_GUIDE.md) 与 [MIGRATION.md](../../MIGRATION.md)。
