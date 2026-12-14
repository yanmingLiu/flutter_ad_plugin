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

- 接入核心层 `FullscreenShowSession` 收口全屏展示超时、恢复解锁与原生终止排空保护；移除 `part / part of` 并收口公开导出（仅公开 `MaxPlatform`）。
- 清理残留无效 `ios/` 目录，接入 Pub Workspace 与 `flutter_lints: ^6.0.0`，全包 DartDoc 注释中文化。

## 0.3.1

- 加固全屏展示销毁与超时后的句柄排空保护，完善负收益过滤与原生宽高比兜底。
