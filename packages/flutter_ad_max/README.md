# flutter_ad_max

基于 `applovin_max` 的 AppLovin MAX 聚合平台适配器。

## 支持能力

- **支持广告类型**：`open`、`interstitial`、`rewarded`、`native`、`double_native`、`banner`，以及 MAX Mediation Debugger 调试入口。
- **公开 API 收口**：主入口 `package:flutter_ad_max/flutter_ad_max.dart` 自动重导出 `flutter_ad_core`，本包仅额外公开 `MaxPlatform`。

## 最小依赖示例

```yaml
dependencies:
  flutter_ad_max:
    git:
      url: https://github.com/yanmingLiu/flutter_ad_plugin.git
      path: packages/flutter_ad_max
      ref: v0.4.0
```

完整架构、JSON 配置、5×13 聚合配置及旧版升级指引，请参考 [README.md](../../README.md)、[AI_INTEGRATION_GUIDE.md](../../AI_INTEGRATION_GUIDE.md) 与 [MIGRATION.md](../../MIGRATION.md)。
