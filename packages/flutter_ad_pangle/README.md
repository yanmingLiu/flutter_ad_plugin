# flutter_ad_pangle

基于 Pangle Mediation（Android `pag-sdk-m` / iOS `Ads-Global-M`）的穿山甲海外聚合平台适配器。

## 支持能力

- **支持广告类型**：`open`、`interstitial`、`rewarded`，以及 Pangle Mediation Test Suite 调试入口（iOS 可通过 `ENABLE_PANGLE_TEST_SUITE=1 pod install` 按需启用）。
- **公开 API 收口**：主入口 `package:flutter_ad_pangle/flutter_ad_pangle.dart` 自动重导出 `flutter_ad_core`，本包仅额外公开 `PanglePlatform`、`PanglePrivacyConfig`、`PangleAdError`、`PangleInitializationInfo`、`PangleDebuggerResult`。

## 最小依赖示例

```yaml
dependencies:
  flutter_ad_pangle:
    git:
      url: https://github.com/yanmingLiu/flutter_ad_plugin.git
      path: packages/flutter_ad_pangle
      ref: v0.4.2
```

完整架构、JSON 配置、5×13 聚合配置及旧版升级指引，请参考 [README.md](../../README.md)、[AI_INTEGRATION_GUIDE.md](../../AI_INTEGRATION_GUIDE.md) 与 [MIGRATION.md](../../MIGRATION.md)。
