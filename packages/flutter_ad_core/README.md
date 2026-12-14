# flutter_ad_core

零广告 SDK 依赖的核心广告编排引擎，提供配置解析、缓存池、频次/冷却防护、瀑布流加载、展示互斥及事件归因模型。

## 支持能力

- **支持广告类型**：抽象全屏（`open` / `interstitial` / `rewarded` / `rewarded_interstitial`）与内嵌（`banner` / `native` / `double_native`）适配器协议。
- **公开 API 收口**：主入口 `package:flutter_ad_core/flutter_ad_core.dart` 仅导出主门面 `AdPlugin`、配置/事件/标识/结果模型与平台扩展协议（`AdPlatform`、`AdAdapter` 等）；业务侧无需直接引入内部引擎服务。

## 最小依赖示例

```yaml
dependencies:
  flutter_ad_core:
    git:
      url: https://github.com/yanmingLiu/flutter_ad_plugin.git
      path: packages/flutter_ad_core
      ref: v0.4.4
```

> 说明：业务工程通常直接引入对应聚合平台分包（已自动导出 `flutter_ad_core`），无需单独声明本包。若在已引入任意平台分包的工程中仍需显式声明 `flutter_ad_core`，必须将 `git.ref` 改为 `v0.4.4` 对应的完整 40 位 commit SHA（避免与平台包的相对路径依赖冲突），不可填 `ref: v0.4.4`。

完整架构、JSON 配置、AI 自动集成及旧版升级指引，请参考 [README.md](../../README.md)、[AI_INTEGRATION_GUIDE.md](../../AI_INTEGRATION_GUIDE.md) 与 [MIGRATION.md](../../MIGRATION.md)。

## 切换配置时保留全屏广告

`await plugin.updateConfig(config, retainFullscreen: const {PlacementType("play")});`

默认清空缓存。指定广告位仍可用时，已缓存的旧单元优先展示，后续请求使用新配置。若必须立即下线旧单元，请勿保留对应广告位。
