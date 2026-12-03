# Changelog

## 0.4.0

- **重大整理**：按 Flutter `lib/src/` 规范拆分核心引擎并移除旧顶层文件（`engine.dart` / `models.dart` / `platform.dart` / `ad_plugin.dart`），收紧内部服务导出面；请统一从 `package:flutter_ad_core/flutter_ad_core.dart` 导入。
- 接入 Dart Pub Workspace 与 `flutter_lints: ^6.0.0`，新增公共 `FullscreenShowSession` 全屏展示会话状态机。
- 简化 `AdCacheService` 存储结构，移除冗余 `_AdPluginOptions`，`AppLogger` 默认关闭 ANSI 颜色输出，全量 DartDoc 注释中文化。

## 0.3.1

- 完善全屏展示生命周期守护与双轮原生展示去重，提升初始化重试与异常恢复稳定性。
