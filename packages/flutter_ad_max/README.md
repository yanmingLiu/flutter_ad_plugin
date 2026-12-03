# flutter_ad_max

基于 `applovin_max` 的 AppLovin MAX 聚合平台适配器。

## 支持能力

- 支持广告类型：open、interstitial、rewarded、native、double_native、banner，以及 MAX Mediation Debugger 调试入口。
- 说明：内置全屏展示句柄归属隔离与销毁/超时排空保护，避免错位回调污染新请求。

## 最小依赖示例

```yaml
dependencies:
  flutter_ad_core:
    path: packages/flutter_ad_core
  flutter_ad_max:
    path: packages/flutter_ad_max
```

完整架构、JSON 配置说明及 5×13 多源聚合验证指南，请参考仓库根目录的 [README.md](../../README.md) 与 [AI_INTEGRATION_GUIDE.md](../../AI_INTEGRATION_GUIDE.md)。
