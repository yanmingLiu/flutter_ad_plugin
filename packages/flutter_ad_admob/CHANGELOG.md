# Changelog

## 0.4.4

- 同步 flutter_ad_core 0.4.4，支持配置切换时按广告位保留全屏缓存。

## 0.4.3

- 随 Core 同步发布开屏预加载更新。

## 0.4.2

- 简化测试设备配置和初始化日志，通过 Ad Inspector 检查广告网络。

## 0.4.1

- 随 `flutter_ad_plugin` `v0.4.1` 统一发布并对齐全仓版本号。

## 0.4.0

- 拆分单文件实现为 `lib/src/` 标准模块结构并收口公开导出（公开 `AdmobPlatform`、`NativeAdView` 及 UMP 类），清理残留无效 `ios/` 目录，接入 Pub Workspace 与 `flutter_lints: ^6.0.0`。
- 新增轻量 Google UMP 封装 `AdmobConsent`（含响应式 `privacyOptionsRequired`、`showPrivacyOptionsForm` 互斥保护与 `reset`），并在全包中文化 DartDoc 注释与切换标准 `package:flutter_ad_core/flutter_ad_core.dart` 导入。

## 0.3.1

- 对齐核心编排引擎 `0.3.1` 接口，修复原生视图按钮常量及初始化配置合并问题。
