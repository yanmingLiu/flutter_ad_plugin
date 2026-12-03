# Changelog

## 0.4.0

- 拆分单文件实现为 `lib/src/` 标准模块结构并收口公开导出（仅公开 `AdmobPlatform` 与 `NativeAdView`），清理残留无效 `ios/` 目录，接入 Pub Workspace 与 `flutter_lints: ^6.0.0`。
- 切换为标准 `package:flutter_ad_core/flutter_ad_core.dart` 导入，全包 DartDoc 注释统一中文化。

## 0.3.1

- 对齐核心编排引擎 `0.3.1` 接口，修复原生视图按钮常量及初始化配置合并问题。
