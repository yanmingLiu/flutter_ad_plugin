# Changelog

## 0.4.0

- **架构拆分与兼容策略**：按 Flutter `lib/src/` 规范拆分核心引擎（`models/`、`platform/`、`engine/`、`ad_plugin.dart`）；为确保 `0.4.0` 平滑升级，旧顶层路径（`engine.dart` / `models.dart` / `platform.dart` / `ad_plugin.dart`）保留带 `@Deprecated` 提示的转发入口，`flutter_ad_core.dart` 暂保留原有引擎服务过渡导出（计划于 `0.5.0` 正式移除），推荐统一使用 `package:flutter_ad_core/flutter_ad_core.dart` 与 `AdPlugin`。
- 接入 Dart Pub Workspace 与 `flutter_lints: ^6.0.0`；修复 `CommonLoaderMixin.loadWithCompleter` 等待挂起 `startLoad` 时可能卡住超时返回的问题；新增公共 `FullscreenShowSession` 全屏展示会话状态机。
- 简化 `AdCacheService` 存储结构，移除冗余 `_AdPluginOptions`，`AppLogger` 默认关闭 ANSI 颜色输出，全量 DartDoc 注释中文化。

## 0.3.1

- 完善全屏展示生命周期守护与双轮原生展示去重，提升初始化重试与异常恢复稳定性。
