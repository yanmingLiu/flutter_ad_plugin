# flutter_ad_pangle

基于 Pangle Mediation（Android `pag-sdk-m` / iOS `Ads-Global-M`）的穿山甲海外聚合平台适配器。

## 支持能力

- 支持广告类型：open、interstitial、rewarded，以及 Pangle Mediation Test Suite 调试入口。
- 说明：iOS 调试套件可通过 `ENABLE_PANGLE_TEST_SUITE=1 pod install` 按需启用；支持展示关闭后迟到收益回调归因窗口。

## 最小依赖示例

```yaml
dependencies:
  flutter_ad_core:
    path: packages/flutter_ad_core
  flutter_ad_pangle:
    path: packages/flutter_ad_pangle
```

完整架构、JSON 配置说明及 5×13 多源聚合验证指南，请参考仓库根目录的 [README.md](../../README.md) 与 [AI_INTEGRATION_GUIDE.md](../../AI_INTEGRATION_GUIDE.md)。
