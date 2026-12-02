# Changelog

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
- **Docs**: 新增 [docs/PANGLE_INTEGRATION.md](docs/PANGLE_INTEGRATION.md) 记录双端锁定版本矩阵、iOS AdMob 阻塞说明、Android 精确 `exclude pag-sdk` 与 `Request(activity)` 规范及 Release 测试套件剥离流程；更新 `README.md` 分包接入说明并清理过时 `FullscreenNativePresenter` 描述。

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
