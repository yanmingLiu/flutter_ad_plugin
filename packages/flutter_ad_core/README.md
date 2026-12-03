# flutter_ad_core

零广告 SDK 依赖的核心广告编排引擎，提供配置解析、缓存池、频次/冷却防护、瀑布流加载、展示互斥及事件归因模型。

## 支持能力

- 支持广告类型：支持抽象全屏（open / interstitial / rewarded / rewarded_interstitial）与内嵌（banner / native / double_native）适配器接口。
- 说明：业务侧通常与具体的聚合平台分包（`flutter_ad_admob`、`flutter_ad_max`、`flutter_ad_topon`、`flutter_ad_pangle`、`flutter_ad_cloudx`）按需组合使用。

## 最小依赖示例

```yaml
dependencies:
  flutter_ad_core:
    path: packages/flutter_ad_core
```

完整架构、JSON 配置说明及 5×13 多源聚合验证指南，请参考仓库根目录的 [README.md](../../README.md) 与 [AI_INTEGRATION_GUIDE.md](../../AI_INTEGRATION_GUIDE.md)。
