# flutter_ad_topon

基于 `secmtp_sdk` 的 TopOn 聚合平台适配器，内置 Debug UI 原生桥接。

## 支持能力

- 支持广告类型：open、interstitial、rewarded、native、double_native、banner，以及 TopOn Debugger UI 调试入口。
- 说明：支持 iOS `ENABLE_TOPON_DEBUG_UI=1` 按需接入调试套件，并对 Android `secmtp_sdk` 异步调用与元数据查询做了超时兜底。

## 最小依赖示例

```yaml
dependencies:
  flutter_ad_core:
    path: packages/flutter_ad_core
  flutter_ad_topon:
    path: packages/flutter_ad_topon
```

完整架构、JSON 配置说明及 5×13 多源聚合验证指南，请参考仓库根目录的 [README.md](../../README.md) 与 [AI_INTEGRATION_GUIDE.md](../../AI_INTEGRATION_GUIDE.md)。
