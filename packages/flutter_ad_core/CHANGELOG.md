# Changelog

## 0.4.4

- 新增可选参数 `AdPlugin.updateConfig(retainFullscreen: ...)`，保留仍启用的指定全屏广告位库存及归因，后续加载使用新配置。默认仍清空缓存。

## 0.4.3

- 支持初始化期间按平台就绪状态预加载开屏广告，并展示已缓存的开屏广告。

## 0.4.2

- 并行初始化各注册平台和广告配置，保留完整初始化的等待语义。

## 0.4.1

- 随 `flutter_ad_plugin` `v0.4.1` 统一发布并对齐全仓版本号。

## 0.4.0

- **架构拆分与公开 API 收口（破坏性清理）**：按 Flutter `lib/src/` 规范拆分核心引擎（`models/`、`platform/`、`engine/`、`ad_plugin.dart`），移除旧顶层入口（`engine.dart` / `models.dart` / `platform.dart` / `ad_plugin.dart`）及内部引擎服务（`AdCacheService`、`AdDisplayGuard`、`AdEventMapper`、`AdLoaderService`、`AdPresenter`）的公开导出；外部请统一使用 `package:flutter_ad_core/flutter_ad_core.dart` 与 `AdPlugin`。
- 接入 Dart Pub Workspace 与 `flutter_lints: ^6.0.0`；修复 `CommonLoaderMixin.loadWithCompleter` 等待挂起 `startLoad` 时可能卡住超时返回的问题；新增公共 `FullscreenShowSession` 全屏展示会话状态机。
- 简化 `AdCacheService` 存储结构，移除冗余 `_AdPluginOptions`，`AppLogger` 支持通过 `colorEnabled` 开关控制彩色输出（默认开启），全量 DartDoc 注释中文化。

## 0.3.1

- 完善全屏展示生命周期守护与双轮原生展示去重，提升初始化重试与异常恢复稳定性。
