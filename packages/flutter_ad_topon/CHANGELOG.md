# Changelog

## 0.4.4

- 同步 flutter_ad_core 0.4.4，支持配置切换时按广告位保留全屏缓存。

## 0.4.3

- 随 Core 同步发布开屏预加载更新。

## 0.4.2

- 随 Core 同步发布并行初始化更新。

## 0.4.1

- 随 `flutter_ad_plugin` `v0.4.1` 统一发布并对齐全仓版本号。

## 0.4.0

- **原生底座迁移与包名正式化**：Android 插件由 Java 迁移为 Kotlin 且包名变更为 `io.github.yanmingliu.flutter_ad_topon`（Gradle `version` 统一为 `0.4.0`），iOS 插件由 Objective-C 迁移为 Swift。
- 接入核心层 `FullscreenShowSession` 统一全屏展示生命周期状态机；移除 `part / part of` 并收口公开导出（仅公开 `TopOnPlatform` 与 `TopOnAdError`），接入 Pub Workspace 与 `flutter_lints: ^6.0.0`，注释全面中文化。

## 0.3.1

- 修复 Android 初始化日志设置阻塞，补充全屏展示超时、关闭恢复与元数据查询超时边界。
