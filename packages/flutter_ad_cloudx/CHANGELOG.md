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

- 移除 `part / part of` 改为标准 `lib/src/` 模块导入并收口公开导出（仅公开 `CloudXPlatform`、`CloudXPrivacyConfig`、`CloudXAdError`），接入 Pub Workspace 与 `flutter_lints: ^6.0.0`，全包 DartDoc 注释统一中文化。

## 0.3.1

- 修复连续多次展示同一广告位时缺失 placement 标识导致回调路由丢失的问题。
