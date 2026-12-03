# Changelog

## 0.4.0

- **Android 包名正式化与公开 API 收口**：将 Android namespace 与包路径从 `com.example.flutter_ad_pangle` 迁移为 `io.github.yanmingliu.flutter_ad_pangle`（Gradle `version` 统一为 `0.4.0`），移除 Manifest 中过时的 `package` 属性，并收口公开导出（仅公开 `PanglePlatform`、`PanglePrivacyConfig`、`PangleAdError`、`PangleInitializationInfo`、`PangleDebuggerResult`）。
- 移除 `part / part of` 改为标准模块导入，接入 Pub Workspace 与 `flutter_lints: ^6.0.0`，Dart 源码注释全面中文化。

## 0.3.1

- 加固异步销毁二次校验、iOS 引擎分离清理与 Android 调试页 Activity 检查。
