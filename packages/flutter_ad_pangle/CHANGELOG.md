# Changelog

## 0.4.4

- 同步 flutter_ad_core 0.4.4，支持配置切换时按广告位保留全屏缓存。

## 0.4.3

- 随 Core 同步发布开屏预加载更新。

## 0.4.2

- 随 Core 同步发布并行初始化更新。

## 0.4.1

- 将 Pangle 聚合底座版本对齐为 Android `com.pangle.global:pag-sdk-m:8.4.6.6`（内置 `PAGSdk 8.4.0.5`）与 iOS `Ads-Global-M 8.4.7.0`（内置 `PAGAdSDK 8.4.0.9`），与官方最新 MAX / AdMob / TopOn / CloudX Pangle 适配器版本匹配，消除 MAX Mediation Debugger 版本不一致告警。

## 0.4.0

- **Android 包名正式化与公开 API 收口**：将 Android namespace 与包路径从 `com.example.flutter_ad_pangle` 迁移为 `io.github.yanmingliu.flutter_ad_pangle`（Gradle `version` 统一为 `0.4.0`），移除 Manifest 中过时的 `package` 属性，并收口公开导出（仅公开 `PanglePlatform`、`PanglePrivacyConfig`、`PangleAdError`、`PangleInitializationInfo`、`PangleDebuggerResult`）。
- 移除 `part / part of` 改为标准模块导入，接入 Pub Workspace 与 `flutter_lints: ^6.0.0`，Dart 源码注释全面中文化。

## 0.3.1

- 加固异步销毁二次校验、iOS 引擎分离清理与 Android 调试页 Activity 检查。
