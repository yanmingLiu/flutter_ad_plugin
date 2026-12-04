# flutter_ad_cloudx

基于 `cloudx_flutter` 的 CloudX 聚合平台适配器。

## 支持能力

- **支持广告类型**：`interstitial`、`rewarded`，以及 CloudX 调试日志、隐私合规配置与原生 Mediation Debugger 入口。
- **公开 API 收口**：主入口 `package:flutter_ad_cloudx/flutter_ad_cloudx.dart` 自动重导出 `flutter_ad_core`，本包仅额外公开 `CloudXPlatform`、`CloudXPrivacyConfig`、`CloudXAdError`。

## 最小依赖示例

```yaml
dependencies:
  flutter_ad_cloudx:
    git:
      url: https://github.com/yanmingLiu/flutter_ad_plugin.git
      path: packages/flutter_ad_cloudx
      ref: v0.4.2
```

完整架构、JSON 配置、5×13 聚合配置及旧版升级指引，请参考 [README.md](../../README.md)、[AI_INTEGRATION_GUIDE.md](../../AI_INTEGRATION_GUIDE.md) 与 [MIGRATION.md](../../MIGRATION.md)。
