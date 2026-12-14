# Changelog

## 0.4.4 - 2026-12-14

- 新增可选参数 `AdPlugin.updateConfig(retainFullscreen: ...)`，保留仍启用的指定全屏广告位库存及归因，后续加载使用新配置。默认仍清空缓存。

## 0.4.3 - 2026-12-04

- 新增 `preloadOpen()` 和 `showCachedOpen()`，支持在完整初始化结束前使用已就绪平台加载并展示开屏广告。
- 保留 `init()` 的完整初始化语义，更新 AI 接入指南与开屏时序回归测试。

## 0.4.2 - 2026-12-04

- 并行启动各平台 SDK 与配置加载，`init()` 在全部完成后返回。
- 简化 AdMob 初始化日志与测试设备配置，更新 AI 接入指南。

## 0.4.1 - 2026-12-04

- **Pangle 聚合底座版本对齐（双端 MAX Mediation Debugger 13/13 全绿）**：将 `flutter_ad_pangle` 原生聚合底座对齐为 Android `com.pangle.global:pag-sdk-m:8.4.6.6`（内置 `PAGSdk 8.4.0.5`，与 AdMob / MAX / CloudX `8.4.0.5.0` 适配器精确匹配）与 iOS `Ads-Global-M 8.4.7.0`（内置 `PAGAdSDK 8.4.0.9`，与 MAX `8.4.0.9.0` / TopOn `8.4.0.9.2.0` 适配器精确匹配）。
- **iOS Pangle 入站适配器全面收敛至 `LocalPodspecs`**：移除 `example/ios/Runner/Frameworks/` 中陈旧的 3 个 `8.1.x` 手动 `.xcframework`（`PangleAdapter`、`AppLovinMediationByteDanceAdapter`、`AnyThinkPangleAdapter`），改为由 `example/ios/LocalPodspecs/` 直接拉取官方最新 `8.4.x` 压缩包并将依赖由 `Ads-Global` 替换为 `Ads-Global-M`；仅保留官方未发 Pod 的 `PAGMAdmobAdapter.xcframework`。
- **补齐 iOS 13 源完整 `SKAdNetworkItems` 与集成文档**：`example/ios/Runner/Info.plist` 通过 AppLovin MAX 官方多网络 SKAN 接口补齐至 258 个唯一 ID；更新 `AI_INTEGRATION_GUIDE.md`、`README.md` 与 `example/README.md`（含 Xcode 16 `Runner.debug.dylib` 符号校验命令、多网络 SKAN 补齐方式及 MAX `already owned` 排障说明）。

## 0.4.0 - 2026-12-03

- **工程与包规范（Dart Pub Workspace + `flutter_lints ^6.0.0`）**：新增根目录 `pubspec.yaml` 启用 Pub Workspace，统一全仓 Dart/Flutter 依赖与单一 `pubspec.lock`；升级 7 个子工程 `flutter_lints` 至 `^6.0.0` 并启用 `unawaited_futures`、`directives_ordering`、`cancel_subscriptions`、`close_sinks`、`avoid_print` 等严格检查；清理 `flutter_ad_admob` 与 `flutter_ad_max` 残留无效 `ios/` 目录，并补齐 6 个子包独立的 `README.md`、`CHANGELOG.md`、`LICENSE`。
- **Core 与平台模块架构重构与公开 API 收口（`lib/src/` + `FullscreenShowSession`，破坏性清理）**：
  - 将 `flutter_ad_core` 原巨石内部文件拆分并迁入 `lib/src/`（`models/`、`platform/`、`engine/`、`ad_plugin.dart`），并彻底收口 6 个子包的公开 API：移除旧顶层转发入口（`engine.dart`、`models.dart`、`platform.dart`、`ad_plugin.dart`），将核心内部引擎服务（`AdCacheService`、`AdDisplayGuard`、`AdEventMapper`、`AdLoaderService`、`AdPresenter`）及各平台内部适配器/事件总线/句柄收归 `lib/src/`，平台包仅公开 `*Platform` 与必要配置/视图类。
  - 修复 `CommonLoaderMixin.loadWithCompleter` 等待挂起 `startLoad` Future 时可能卡住超时返回的问题；抽取公共全屏展示状态机 [FullscreenShowSession](packages/flutter_ad_core/lib/src/platform/fullscreen_show_session.dart) 统一管理看门狗超时、前后台恢复解锁、原生终止排空与销毁结算，确保 `recoverDismissedShow` 在宿主 `onAdShowed` 之前完成注册，接入 `flutter_ad_max` 与 `flutter_ad_topon`；消除全仓 `part / part of`，将 `flutter_ad_admob` 拆分为 `lib/src/` 模块。
  - 简化 `AdCacheService` 槽位/错误分离存储，删除冗余 `_AdPluginOptions`，清理废弃历史文档（`EVENTBUS_ARCHITECTURE.md`、`plugin-architecture.html`），全仓 Dart/原生源码注释统一规范中文化，`AppLogger` 默认输出彩色日志（可通过 `colorEnabled: false` 关闭）。
  - `flutter_ad_admob` 新增轻量 Google UMP 封装 `AdmobConsent`（支持响应式 `privacyOptionsRequired`、双表单入口互斥与测试重置）；`example` 混合业务页与单平台测试页直接集成全部 5 大聚合平台。
- **原生包名正式化与版本统一**：
  - 将 `flutter_ad_pangle` 与 `flutter_ad_topon` 的 Android 包名从 `com.example.*` 正式替换为 `io.github.yanmingliu.flutter_ad_pangle` 与 `io.github.yanmingliu.flutter_ad_topon`，统一双端版本号为 `0.4.0`。
  - 将 `flutter_ad_topon` 原生插件由 Java / Objective-C 统一迁移为 Android Kotlin + iOS Swift（保持 `TPNiOS 6.5.82`、`ENABLE_TOPON_DEBUG_UI=1` 及反射调用语义不变）。
- **迁移提示（不兼容旧版）**：旧版（`0.1.x`–`0.3.x`）宿主升级时，请按照 [MIGRATION.md](MIGRATION.md) 将依赖锁至 `ref: v0.4.0`、统一改为 `package:flutter_ad_core/flutter_ad_core.dart` / 平台包主入口，并将内部类调用收敛到 `AdPlugin` 与 `*Platform`；若 iOS 增量升级后遇 `FlutterAdTopOnPlugin` 模块重复定义错误，清理 `build/ios/*/flutter_ad_topon` 后重新运行 `pod install` 即可。

## 0.3.1 - 2026-12-02

- 修复 TopOn Android 初始化等待日志设置回调的问题，恢复广告测试页和原生调试入口。
- Demo 增加 TopOn 和 CloudX 的官方测试配置及独立测试页。CloudX 使用公开插屏广告位和对应的应用标识。
- 补充 Pangle iOS 调试套件启用步骤和启动失败提示，更新 Demo 文档和架构入口。

## 0.3.0 - 2026-12-02

- 新增 CloudX 分包，支持插屏和激励视频。原生 Debug UI 已接入 AdMob、MAX、TopOn、Pangle 和 CloudX。
- demo 新增单平台测试页、AdMob + Pangle 混合业务页和五个平台的调试入口。前后台监听使用 `flutter_fgbg`。
- 支持配置 AdMob 测试设备 ID，MAX 调用方可以等待调试入口返回。
- 整理平台适配器和回调路由，保护 TopOn 与 MAX 的广告句柄归属，收拢 Pangle 与 CloudX 展示生命周期。Core 双轮展示会跳过重复配置的公共广告位。
- **迁移**：第三方广告源适配器由宿主按需配置。移除 `PangleDependencyValidator`，使用该 API 的宿主需自行校验选配适配器版本。

## 0.2.2 - 2026-11-30

- **Pangle (`flutter_ad_pangle`)**: 新增 Pangle Mediation（iOS `Ads-Global-M 8.5.6.2` / Android `com.pangle.global:pag-sdk-m:8.5.6.0`）独立分包，基于 Swift/ObjC 与 Kotlin 实现 `MethodChannel`/`EventChannel` 桥接，一期支持 `open`、`interstitial`、`rewarded` 三种全屏广告格式。
- **Pangle 能力与风控**: 新增 `PanglePlatform`、`PanglePrivacyConfig`、`PangleDependencyValidator`（校验 Moloco 聚合版本门槛：iOS `>= 8.4.7.0` / Android `>= 8.2.6.6`）；在 Dart 层统一执行 `revenue * 1_000_000` 换算、事件去重、仅 `rewarded` 回调发奖及展示关闭后 30 秒迟到收益归因窗口。
- **Core (`flutter_ad_core`)**: `AdSource` 新增 `AdSource.pangle`；`AdLoadResult` 新增可选 `estimatedRevenue` 字段，并由 `AdLoaderService._waterfallLoad` 在 `AdEventType.loadSucceeded` 事件中透传至 `AdEvent.estimatedRevenue`（对 `Admob` / `Max` / `TopOn` 向后兼容）。
- Core 修复配置切换后的旧请求回填，以及全屏并发展示和异常解锁。
- **Docs**: 新增 `docs/PANGLE_INTEGRATION.md`（历史版本文档） 记录双端锁定版本矩阵、iOS AdMob 阻塞说明、Android 精确 `exclude pag-sdk` 与 `Request(activity)` 规范及 Release 测试套件剥离流程；更新 `README.md` 分包接入说明并清理过时 `FullscreenNativePresenter` 描述。

## 0.2.1 - 2026-11-24

- Core: 扩充公开入口导出清单（补充导出 `AdConfigParser`、`AdConfig`、`AdLoaderService`、`AdPresenter`、`AdCacheService`、`AdDisplayGuard` 等全部引擎与数据模型类型）。
- MAX / AdMob / TopOn: 级联导出全套 Core API，宿主项目无需显式声明 Core 即可直接构建追加瀑布流与高级调度服务，彻底消除 Git 传递依赖的解析冲突。
- 测试: 清理各子包测试用例中冗余的 `models.dart` 导入。

## 0.2.0 - 2026-11-24

- Breaking: 仅支持 `packages/` 下的分包接入。迁移方式见 README。
- 示例和回归测试改用分包，移除仓库根目录的聚合包与重复实现。
- Core 公开导出 `AdType`，双 Native 达到整组数量后才进入缓存。
- 修复 AdMob 激励回调提前清空和 MAX 同广告位并发请求覆盖。
- TopOn 从缓存广告读取加载估值与广告网络，开屏关闭与全屏事件归因按实际回包处理。

## 0.1.1

- feat: 在广告事件 `AdEvent` 中增加 `estimatedRevenue` 预估收益字段，并在 `income` 时输出。
  - MAX: 在广告加载完成时获取预估收益（`revenue * 1000000`），在 `income` 收益事件触发时回调透出。
  - TopOn: 在广告加载完成时从响应参数提取预估收益（`* 1000000`），在 `income` 收益事件触发时回调透出。
  - AdMob: 维持在 `income` 阶段回调，SDK 未返回预估收益时默认返回 `0`。
  - 同步更新主包及单组件拆分子包（`flutter_ad_core`、`flutter_ad_max`、`flutter_ad_admob`、`flutter_ad_topon`）。

## 0.1.0

- Restructured repository to reusable Flutter package form.
- Added public package entrypoint `lib/flutter_ad_plugin.dart`.
- Added injectable initialization API:
  - `AdConfigRepository`
  - `AdEventReporter`
- Kept existing ad orchestration features:
  - placement model
  - preload/show flow
  - fullscreen guard & cooldown policies
  - native ad loading/rendering
- Added iOS native ad factory implementation and registration for `homeListTile`.
- Added `example/` app demonstrating package integration.
- Added package-level README for Git dependency usage.
