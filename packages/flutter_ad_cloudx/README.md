# flutter_ad_cloudx

基于 `cloudx_flutter` 的 CloudX 聚合平台适配器。

## 支持能力

- 支持广告类型：interstitial、rewarded，以及 CloudX 调试日志/测试配置支持。
- 说明：包含原生全局回调到多广告位句柄的智能路由与并发归属保护。

## 最小依赖示例

```yaml
dependencies:
  flutter_ad_core:
    path: packages/flutter_ad_core
  flutter_ad_cloudx:
    path: packages/flutter_ad_cloudx
```

完整架构、JSON 配置说明及 5×13 多源聚合验证指南，请参考仓库根目录的 [README.md](../../README.md) 与 [AI_INTEGRATION_GUIDE.md](../../AI_INTEGRATION_GUIDE.md)。
