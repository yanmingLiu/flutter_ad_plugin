# flutter_ad_admob

基于 `google_mobile_ads` 的 AdMob 聚合平台适配器。

## 支持能力

- 支持广告类型：open、interstitial、rewarded、rewarded_interstitial、native、double_native、banner，以及 AdMob Ad Inspector 调试入口。
- 说明：支持配置测试设备 ID，并在初始化阶段合并保留原有 `RequestConfiguration` 配置。

## 最小依赖示例

```yaml
dependencies:
  flutter_ad_core:
    path: packages/flutter_ad_core
  flutter_ad_admob:
    path: packages/flutter_ad_admob
```

完整架构、JSON 配置说明及 5×13 多源聚合验证指南，请参考仓库根目录的 [README.md](../../README.md) 与 [AI_INTEGRATION_GUIDE.md](../../AI_INTEGRATION_GUIDE.md)。
