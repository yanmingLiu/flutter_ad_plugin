# CloudX 平台接入实施计划（插屏 + 激励）

> **状态**：已完成（代码、测试、文档、Android/iOS 构建均已核验；真实填充/收益待宿主真机阶段）
> **日期**：2026-12-01
> **适用仓库版本**：`0.2.2`
> **范围**：新增 `packages/flutter_ad_cloudx`，一期只支持 `interstitial`（插屏/插页）与 `rewarded`（激励）
> **相关文档**：[Pangle 实施计划](implementation_plan.md)（并列，不覆盖原文件）
> **来源**：本仓库会话评审计划落盘；实施过程中在本文件第 12 节回填进度与验收记录

---

## 0. 计划文档化说明

本文档是 CloudX 接入的实施依据与验收记录载体。批准实施后，按第 9 节顺序推进，并在第 12 节逐项回填：

- `flutter analyze` / `flutter test` / Android / iOS 构建的实际命令与结果；
- 已核验、未验证、阻塞项的如实记录；
- 与代码最终状态一致的偏差说明（如有）。

本文档不替代 [PANGLE_INTEGRATION.md](PANGLE_INTEGRATION.md)（Pangle 接入指南），也不修改 [implementation_plan.md](implementation_plan.md)（Pangle 实施计划）。

---

## 1. 目标与成功标准

### 1.1 目标

在现有多包解耦架构中新增 `packages/flutter_ad_cloudx`，把 CloudX 接入 `flutter_ad_core` 的加载、缓存、瀑布流、全屏互斥、冷却和事件归因链路。一期只支持 **`interstitial`（插屏/插页）** 与 **`rewarded`（激励）** 两种全屏格式。

### 1.2 成功标准

- `flutter_ad_cloudx` 暴露 `CloudXPlatform`，实现 `AdPlatform` / `FullscreenAdAdapter` 契约，`source == AdSource.cloudx`。
- JSON 配置中 `source/ad_source: cloudx` 的 `interstitial`、`rewarded` 广告位可完成 `preload → loadSucceeded → show → showed/clicked/income/close` 全链路，`rewarded` 仅由显式发奖回调触发 `reward`。
- 加载/展示超时、取消、重复回调、迟到收益、dispose、同 unit 并发等边界有确定行为并被测试覆盖。
- 现有 Core / AdMob / MAX / TopOn / Pangle 测试与行为不回归；Example 能编译并运行 `AD_PLATFORM=cloudx` 配置。
- 文档如实区分「已核验（静态分析/单测/构建）」与「需真机 + 宿主适配器核验（真实填充/收益）」。

---

## 2. 关键决策与假设

| 决策 | 结论 | 理由 |
|---|---|---|
| 接入方式 | 新增纯 Dart 适配分包，依赖官方 `cloudx_flutter ^3.13.0`，**不手写 Android/iOS 原生桥** | CloudX 官方 Flutter SDK 已封装 `CloudXCore 3.13.0`（iOS）与 `io.cloudx:sdk 4.13.0`（Android），并已在本地 `cheer_play` 项目验证使用；自写桥接会重复维护回调与版本矩阵 |
| 支持格式 | `interstitial`、`rewarded`；不注册 `open`、`rewarded_interstitial`、`native`、`double_native`、`banner` | CloudX Flutter API 只暴露 banner/MREC/interstitial/rewarded；`app_open` 与原生格式没有公开加载入口，避免过度承诺 |
| 「插页」语义 | 按 `interstitial`（插屏）实现 | 与仓库既有 `AdType.interstitial` 命名一致；若实际指「插页式激励」，本轮不纳入，可在后续以 `rewarded` 适配复用 |
| 平台实例 | 进程内只允许一个存活 `CloudXPlatform` | `cloudx_flutter` 的 interstitial/rewarded listener 是进程级静态状态，多实例会互相覆盖 |
| 广告位唯一性 | 同一 CloudX ad unit ID 只用于一个业务 placement；适配器对同 unit 的并发加载/已有未消费句柄做 fail-fast | CloudX 回调只携带 `adUnitId`，没有请求/实例 ID，无法可靠区分同 unit 的两个并发请求 |
| 收益口径 | `revenue` 视为 USD eCPM，仅在 Dart 层做一次 `* 1_000_000` 转微单位；合法 0 保留，`null/负数/NaN/Infinity` 不伪造 0 | 与 Pangle/TopOn 现有约定一致；CloudX `CloudXAd.revenue` 注释为 USD |
| 迟到广告 | 加载超时/取消后立即销毁原生 unit，**不缓存迟到加载结果** | CloudX 没有请求代次，迟到回调无法安全归属到新请求；宁可不入缓存，也不误归因 |
| 关闭与补载 | 按 CloudX 官方生命周期：`onAdHidden` 中先 `destroyInterstitial/destroyRewarded`，再让 Core 的 `onClosed` 触发下一次加载 | 官方文档明确“刚展示的广告仍算 showing，须先 destroy 再 load”，否则下一次加载会被拒绝或复用旧实例 |
| 迟到收益 | 关闭后保留句柄 30s（可配置）仅用于路由迟到 `onAdRevenuePaid`；原生 unit 已在 hidden 时销毁，超时/取消/新加载会切断该窗口 | CloudX 回调没有请求代次；保留上下文是为了事件归因而非保持原生对象，属平台已知限制 |
| 网络适配器 | `cloudx_flutter` 只带核心 SDK；各广告网络 adapter 由宿主按需接入；Example 本轮不加入 CloudX 网络 adapter | CloudX adapter 会与 Example 已有 Pangle/AdMob/MAX 的网络 SDK 版本冲突（如 CloudX Pangle adapter 8.3.0.9 vs `Ads-Global-M 8.5.6.2`、Moloco 4.13.0 vs Pangle adapter 4.12.0、Unity 4.21.0 vs 4.20.1、DT 8.5.1 vs 8.5.0），贸然加入会破坏现有 Example 构建 |
| 版本 | 新包版本 `0.2.2`（与当前分包一致），CHANGELOG 记 `Unreleased`；本轮不 bump 其余包、不打 tag | 仓库当前以 `Unreleased → release commit` 流程发布（参见 Pangle 的 `5cbd0e6` / `a6aae74`） |

---

## 3. 现状与依据

### 3.1 仓库现状

- 分层契约位于 `packages/flutter_ad_core/lib/platform.dart`：`AdPlatform`、`FullscreenAdAdapter`、`AdRawCallback`、`CommonLoaderMixin`。
- 数据模型位于 `packages/flutter_ad_core/lib/models.dart`：`AdSource` 目前有 `admob/max/topon/pangle`；`AdLoadResult` 已支持 `estimatedRevenue`。
- 平台装配与事件归因位于 `packages/flutter_ad_core/lib/ad_plugin.dart` 与 `packages/flutter_ad_core/lib/engine.dart`：加载去重按 placement；全屏展示由 `AdDisplayGuard` 串行化；关闭后自动补载。
- 现有最接近的参考实现是 `packages/flutter_ad_pangle/lib/flutter_ad_pangle.dart`：单活守卫、超时/取消、事件去重、30s 迟到收益、`AdLoadResult.estimatedRevenue`。
- TopOn 的 `packages/flutter_ad_topon/lib/flutter_ad_topon.dart` 展示了进程级 listener hub 的路由方式。
- 仓库当前没有任何 CloudX 引用。

### 3.2 CloudX 官方 SDK 依据

- 官方 Flutter SDK：`cloudx_flutter` `3.13.0`，本机源码位于 `~/.pub-cache/hosted/pub.dev/cloudx_flutter-3.13.0`。
- 原生版本：iOS `CloudXCore 3.13.0`；Android `io.cloudx:sdk 4.13.0`。
- 公开 API：`CloudX.initialize`、`setInterstitialListener`、`setRewardedListener`、`loadInterstitial`、`loadRewarded`、`isInterstitialReady`、`isRewardedReady`、`showInterstitial`、`showRewarded`、`destroyInterstitial`、`destroyRewarded`、`showMediationDebugger`、`setMinLogLevel`、`setHasUserConsent`、`setDoNotSell`。
- 回调对象 `CloudXAd` 携带 `adUnitId`、`networkName`、`revenue`、`placement`；激励回调携带 `CloudXReward(amount, label)`；错误对象为 `CloudXError(code, message, codeName)`。
- 关键限制：listener 是进程级单例，按 format 全局生效；回调只带 `adUnitId`，没有请求/实例 ID；`showInterstitial/showRewarded` 不返回 Future，展示结果只能靠回调。

### 3.3 Example 现状

- `example/lib/platform_test_config.dart` 通过 `AD_PLATFORM` 选择平台。
- `example/lib/integration_templates.dart` 生成对应平台的 JSON 配置。
- `example/lib/main.dart` 负责实例化平台、初始化摘要与调试入口。

---

## 4. 实现改动

### 4.1 Core（最小改动）

| 文件 | 改动 |
|---|---|
| `packages/flutter_ad_core/lib/models.dart` | `AdSource` 增加 `static const AdSource cloudx = AdSource('cloudx');` |
| `packages/flutter_ad_core/test/load_estimated_revenue_test.dart` | 增加 `AdSource.cloudx.name == 'cloudx'` / 相等性断言（与现有 Pangle 断言同组） |

Core 其余逻辑不动：`AdConfigParser` 已支持任意 source 字符串；`AdEventMapper`、瀑布流、全屏守卫、补载均与平台无关。

### 4.2 新增包 `packages/flutter_ad_cloudx`

#### 4.2.1 包结构与依赖

新增：

- `packages/flutter_ad_cloudx/pubspec.yaml`
- `packages/flutter_ad_cloudx/analysis_options.yaml`（`include: ../../analysis_options.yaml`）
- `packages/flutter_ad_cloudx/lib/flutter_ad_cloudx.dart`（单文件，与其它平台分包一致）
- `packages/flutter_ad_cloudx/test/flutter_ad_cloudx_test.dart`
- `packages/flutter_ad_cloudx/pubspec.lock`（`flutter pub get` 生成）

与其它平台分包一致，`flutter_ad_cloudx` 的全部实现（公共 API、gateway、事件路由、handle、adapter）集中在一个文件，不保留 `lib/src/`。

`pubspec.yaml` 关键内容：

```yaml
name: flutter_ad_cloudx
version: 0.2.2
publish_to: 'none'
environment:
  sdk: ^3.10.0
  flutter: ">=3.24.0"
dependencies:
  flutter: {sdk: flutter}
  flutter_ad_core: {path: ../flutter_ad_core}
  cloudx_flutter: ^3.13.0
dev_dependencies:
  flutter_test: {sdk: flutter}
  flutter_lints: ^6.0.0
```

不配置 `flutter.plugin.platforms`（本包无原生代码，原生由 `cloudx_flutter` 提供）。

#### 4.2.2 公开 API

```dart
class CloudXPrivacyConfig {
  const CloudXPrivacyConfig({this.hasUserConsent, this.doNotSell});
  final bool? hasUserConsent;
  final bool? doNotSell;
}

class CloudXAdError implements Exception {
  const CloudXAdError(this.message, {this.code, this.codeName});
  final int? code;
  final String? codeName;
  final String message;
}

double? parseCloudXRevenueMicros(Object? raw); // raw * 1e6，校验同 Pangle

class CloudXPlatform implements AdPlatform {
  CloudXPlatform({
    required String appKey,
    bool logEnabled = false,
    CloudXPrivacyConfig? privacy,
    Duration lateRevenueRetention = const Duration(seconds: 30),
    Duration displayWatchdog = const Duration(seconds: 10),
    @visibleForTesting CloudXGateway? gateway, // 同文件内定义，仅测试注入
    AppLogger? logger,
  });

  AdInitializationStatus get initializationStatus;
  String? get sdkVersion;
  Future<bool> showDebugger();

  @override AdSource get source => AdSource.cloudx;
  @override List<FullscreenAdAdapter> get fullscreenAdapters; // 仅 interstitial、rewarded
  @override List<InlineAdAdapter> get inlineAdapters => const [];
  @override Widget? bannerWidget(Object ad) => null;
  @override Widget? nativeWidget(Object ad, {double height = 280, bool expand = false}) => null;
  @override Future<void> init();
  @override void dispose();
}
```

同一文件内定义公开的 `CloudXGateway` 测试注入点：

```dart
abstract interface class CloudXGateway {
  Future<CloudXInitializationResult> initialize({required String appKey});
  Future<String> getVersion();
  void setMinLogLevel(CloudXLogLevel level);
  void setHasUserConsent(bool? value);
  void setDoNotSell(bool? value);
  Future<bool> showMediationDebugger();
  void setInterstitialListener(CloudXInterstitialListener? listener);
  void setRewardedListener(CloudXRewardedListener? listener);
  void loadInterstitial({required String adUnitId});
  void loadRewarded({required String adUnitId});
  Future<bool> isInterstitialReady({required String adUnitId});
  Future<bool> isRewardedReady({required String adUnitId});
  void showInterstitial({required String adUnitId, String? placement});
  void showRewarded({required String adUnitId, String? placement});
  void destroyInterstitial({required String adUnitId});
  void destroyRewarded({required String adUnitId});
}
```

默认实现 `NativeCloudXGateway` 直接委托 `CloudX` 静态方法。`CloudXGateway` 仅用于本包测试与可替换性，不进入公共 barrel 导出。

#### 4.2.3 初始化、隐私与调试

`CloudXPlatform.init()`：

1. `_disposed` / 已成功 / 并发调用处理（与 Pangle 相同的单次 Future 去重）。
2. `eventHub.install()`：把 `CloudXInterstitialListener` / `CloudXRewardedListener` 设置到 gateway。
3. `logEnabled ? CloudXLogLevel.verbose : CloudXLogLevel.none`。
4. 仅对非 null 的 `privacy.hasUserConsent` / `privacy.doNotSell` 调用 `setHasUserConsent` / `setDoNotSell`，绝不硬编码同意值。
5. `gateway.initialize(appKey: appKey)`；`success == false` 时抛 `CloudXAdError(message, code: errorCode, codeName: errorCodeName)`，状态记 `failed`，允许再次 `init()`。
6. 成功后 `gateway.getVersion()`（失败则 `sdkVersion = null`，不影响初始化成功），状态 `succeeded`。

`dispose()`：`eventHub.dispose()`（取消 timer、销毁所有 unit、失败未决请求）→ 清空 listener → 清空初始化状态 → 释放单活守卫。

`showDebugger()` 委托 `gateway.showMediationDebugger()`；未初始化时返回 `false`，由 Example 抛错提示。

#### 4.2.4 事件路由与句柄状态机

同一文件内的私有 `_CloudXEventHub` 维护：

```text
_pendingByUnit: Map<unitId, CloudXPendingLoad>   // 加载中
_activeByUnit:  Map<unitId, CloudXAdHandle>      // 已加载/展示中
_retainedByUnit: Map<unitId, CloudXAdHandle>     // 关闭后 30s 迟到收益窗口
_unitTypes:     Map<unitId, Set<AdType>>         // 销毁时选择 destroyInterstitial/Rewarded
```

事件映射：

| CloudX SDK 回调 | 路由目标 | Core 回调 / 结果 |
|---|---|---|
| `onAdLoaded(ad)` | `_pendingByUnit[ad.adUnitId]` | 创建 `CloudXAdHandle`，`AdLoadResult.success(network: ad.networkName, estimatedRevenue: parse(ad.revenue))` |
| `onAdLoadFailed(unit, err)` | pending | `AdLoadResult.failure(CloudXAdError(...))` |
| `onAdDisplayed(ad)` | active handle | `AdShowedCallback` + `onAdShowed()`（仅一次） |
| `onAdClicked(ad)` | active/retained | `AdClickedCallback` |
| `onAdRevenuePaid(ad)` | active（已 displayed）优先，否则 retained | `AdPaidCallback(valueMicros, 'USD', network, estimatedRevenue)`，每句柄去重 |
| `onAdHidden(ad)` | active | **先 destroy 原生 unit**，再 `AdClosedCallback` + `onClosed()`（Core 随即补载）；show Future 成功；句柄移入 retained，仅保留 30s 事件路由 |
| `onExpiredAdReloaded(expired, newAd)` | active | 更新已缓存句柄的 network/estimatedRevenue；不额外发 `loadSucceeded` |
| `onAdDisplayFailed(ad, err)` | active | `AdShowFailedCallback`；show Future 失败；立即释放句柄 |
| `onAdReceivedReward(ad, reward)` | active rewarded | `AdRewardedCallback(amount, label, network)`；每句柄去重；关闭后忽略 |
| 无 pending 的 `onAdLoaded`（超时/取消后迟到） | 无 | 立即 destroy 该 unit，不创建句柄、不回填缓存 |

句柄状态：`loaded(active) → showing → dismissed(retained) → released`；`loaded → showFailed → released`。`showed/paid/rewarded/dismissed/showFailed` 幂等去重；`clicked` 允许多次。

`placement` 路由：`show` 时把业务 placement 名传给 `showInterstitial/showRewarded(placement: ...)`；回调若携带 `ad.placement` 且非空，则只匹配 `showPlacement` 相同的句柄；为空时按 unit 匹配。用于隔离关闭后迟到 paid 与下一次展示。

#### 4.2.5 加载 / 展示 / 销毁流程

**加载（`CloudXFullscreenAdapter.load`）**：

1. 校验 `unit.id` 非空、`eventHub` 未 dispose、`cancellationToken` 未取消；类型只允许 `interstitial`/`rewarded`。
2. `eventHub.canStartLoad(unit)`：若同 unit 已有 pending，或已有未 dismissed 的 active 句柄，立即返回 `AdLoadResult.failure(StateError('cloudx_unit_busy'))`，不调用 SDK。
3. 生成内部 `adHandle`（`cloudx_${type.name}_${seq}`，仅本包路由用），注册 `CloudXPendingLoad`（含 `onCallback`、`onLoaded`、`onFailed`）。
4. 调用 `gateway.loadInterstitial/loadRewarded`；同步异常立即 abort + failure。
5. 启动 `Timer(timeout)`；超时/取消/`dispose` 时 `eventHub.abortPending` → 完成 failure（`TimeoutException` 或 `'cancelled'`）→ **强制 destroy 该 unit**（即使存在 retained 旧句柄），迟到 `onAdLoaded` 因无 pending 被销毁。
6. 成功时 `AdLoadResult` 带 `network`、`estimatedRevenue`；不调用 `onLateAdLoaded`（本轮不支持迟到回填）。

**展示（`CloudXFullscreenAdapter.show`）**：

1. 校验句柄属于当前 adapter、未 released、类型一致、eventHub 未 dispose；否则 `AdShowResult.failure(errorReason: 'invalid_cloudx_fullscreen_handle')`。
2. `isInterstitialReady/isRewardedReady`（2s 超时，异常按 false）；false/异常 → 设置 `onCallback`、emit `AdShowFailedCallback`、释放句柄、返回 `errorReason: 'ad_not_ready'`。
3. 绑定 `onCallback/onAdShowed/onClosed`、`showPlacement = placement.name`，启动 `displayWatchdog`。
4. 调用 `gateway.showInterstitial/showRewarded(placement: placement.name)`；同步异常 → emit showFailed + 释放。
5. 等待 `hidden` 或 `displayFailed` 才完成 Future（与仓库全屏契约一致）。`displayWatchdog` 到期仍无 displayed/displayFailed → emit showFailed（`cloudx_show_timeout`）、释放句柄、返回失败。
6. `onAdHidden`：先 `destroyInterstitial/destroyRewarded`，再完成 show Future 并触发 Core 的 `onClosed` 补载；句柄进入 retained 30s，只保留迟到 paid 的事件路由。
7. `onExpiredAdReloaded`：SDK 启用过期重载时，更新已缓存句柄的 network/estimatedRevenue，不触发新的 loadSucceeded。

**销毁（`dispose(Object ad)` / hub.dispose）**：清除回调与 timer，移出 active/retained；无其他引用时 destroy 原生 unit；正在展示的句柄通过 `_onShowFailedComplete` 解除 show Future，避免悬挂。

---

## 5. JSON 配置、公开 API 与数据流

### 5.1 JSON 配置示例

`behavior` 插屏、`level_h` 激励；`open` 如需冷启动可配置 `type: interstitial`：

```json
{
  "ad_cd": 0,
  "load_timeout": 7,
  "rewarded_load_timeout": 20,
  "common_placements": ["behavior"],
  "high_value_placement": "level_h",
  "open": [
    {"source": "cloudx", "weight": 1, "type": "interstitial", "ad_id": "CLOUDX_INTERSTITIAL_UNIT"}
  ],
  "behavior": [
    {"source": "cloudx", "weight": 1, "type": "interstitial", "ad_id": "CLOUDX_INTERSTITIAL_UNIT"}
  ],
  "level_h": [
    {"source": "cloudx", "weight": 1, "type": "rewarded", "ad_id": "CLOUDX_REWARDED_UNIT"}
  ]
}
```

### 5.2 数据流

```text
AdPlugin / AdLoaderService / AdPresenter
  → CloudXFullscreenAdapter
  → CloudXEventHub (pending / active / retained 路由)
  → CloudXGateway (默认 NativeCloudXGateway)
  → cloudx_flutter（MethodChannel cloudx_flutter_sdk）
  → CloudXCore (iOS) / io.cloudx:sdk (Android)
```

### 5.3 公开变化汇总

- `flutter_ad_core`：`AdSource.cloudx`（纯增量）。
- `flutter_ad_cloudx`：`CloudXPlatform`、`CloudXPrivacyConfig`、`CloudXAdError`、`parseCloudXRevenueMicros`、`CloudXGateway`、`CloudXAdHandle`；`CloudXEventHub` 为单文件内的私有实现。
- 无原生 API、无 manifest 权限、无数据库/schema 变化。

---

## 6. 边界与失败模式

| 场景 | 行为 |
|---|---|
| `appKey` 为空 / 构造参数非法 | `ArgumentError`，不触碰 SDK |
| 第二个 `CloudXPlatform` | `StateError`（单活守卫） |
| 初始化失败 | 状态 `failed`，抛 `CloudXAdError`；再次 `init()` 可重试 |
| 未注册 adapter 的格式（`open/native/banner/...`） | Core 报 `No fullscreen adapter registered`，不会误用 CloudX |
| 同 unit 并发加载 / 已有未消费 active 句柄 | fail-fast `cloudx_unit_busy`，不产生歧义回调 |
| 加载超时 / 取消 / dispose | 完成 failure，强制 destroy unit；迟到 loaded 被销毁，不入缓存 |
| `isReady` false/超时/异常 | `ad_not_ready`，emit showFail，释放句柄 |
| show 后无任何展示回调 | `displayWatchdog`（默认 10s）→ `cloudx_show_timeout`，释放锁与句柄 |
| displayFailed | emit showFail、show Future 失败、释放句柄；不记录 close |
| hidden | 先 destroy 原生 unit，再 emit close、show Future 成功；retained 30s 仅事件路由；不重复关闭 |
| 过期重载 | `onExpiredAdReloaded` 更新缓存句柄元数据，不重复 loadSucceeded；重载失败则 ad 不再 ready，需重新 load |
| 重复 showed/paid/closed/reward | 幂等去重；click 可重复 |
| reward 晚于 hidden | 忽略（只有显式 `onAdReceivedReward` 且未 dismissed 才发奖） |
| revenue 非法 | 不产生 income；合法 0 产生 income 0 |
| network 缺失 | 回退到加载时 `networkName` |
| `dispose` | 清 listener、取消 timer、失败 pending、销毁所有 unit；不悬挂 show Future |

---

## 7. 测试与验收

### 7.1 单元 / 集成测试

新增 `packages/flutter_ad_cloudx/test/flutter_ad_cloudx_test.dart`，使用 `_FakeCloudXGateway`（实现 `CloudXGateway`）与 `testWidgets` 假时钟覆盖：

1. **平台与初始化**：空 appKey、单活守卫、dispose 后可重建；成功初始化状态/SDK 版本；失败 → 重试成功；privacy 仅非 null 调用；log level 映射；debugger 透传。
2. **收益解析**：`num`/`String` 转换一次；`0` 保留；`null/负数/NaN/Infinity` 拒绝。
3. **加载生命周期**：成功（network/estimatedRevenue）、失败、超时、取消、同 unit 并发 fail-fast、active 句柄阻塞新加载、迟到 loaded 销毁。
4. **展示生命周期**：not ready、displayed→clicked→hidden、show Future 只在 hidden/displayFailed 完成、displayFailed、watchdog 超时、重复事件去重。
5. **激励与收益**：仅 rewarded 发 reward；reward amount/label；paid 微单位/USD/estimatedRevenue；network 回退；重复 paid 去重；reward 后 hidden 不重复。
6. **迟到收益与路由**：hidden 后 20s 内 paid 归因旧句柄；30s 后释放/销毁；新 show 不污染；同 unit retained + active 时按 `placement` 路由。
7. **销毁清理**：dispose 清 listener、取消 timer、销毁 unit、失败 pending；缓存的句柄 dispose 触发 destroy。
8. **AdPlugin 集成**：真实 `AdPlugin` + `CloudXPlatform(fake gateway)`，配置 `source: cloudx`，验证 `loadRequested/loadSucceeded(estimatedRevenue)/show/showSuccess/clicked/income/close/reward` 与 `AdShowResult`。
9. **Core 回归**：`AdSource.cloudx` 断言。

### 7.2 静态分析与构建

使用本机 Flutter 3.47：

```bash
FLUTTER=/Users/ai3/fvm/versions/3.47/bin/flutter

cd packages/flutter_ad_cloudx
$FLUTTER pub get
$FLUTTER analyze
$FLUTTER test

cd ../flutter_ad_core
$FLUTTER test

cd ../../example
$FLUTTER pub get
$FLUTTER analyze
$FLUTTER build apk --debug \
  --dart-define=AD_PLATFORM=cloudx \
  --dart-define=CLOUDX_APP_KEY=test-app-key \
  --dart-define=CLOUDX_INTERSTITIAL_AD_UNIT_ID=test-interstitial \
  --dart-define=CLOUDX_REWARDED_AD_UNIT_ID=test-rewarded

cd ios && pod install && cd ..
$FLUTTER build ios --no-codesign --debug \
  --dart-define=AD_PLATFORM=cloudx \
  --dart-define=CLOUDX_APP_KEY=test-app-key \
  --dart-define=CLOUDX_INTERSTITIAL_AD_UNIT_ID=test-interstitial \
  --dart-define=CLOUDX_REWARDED_AD_UNIT_ID=test-rewarded
```

若本机缺 Android SDK / CocoaPods 网络或出现构建阻塞，记录具体命令与错误，**不宣称通过**。

### 7.3 真机阶段（不纳入本轮完成标准）

- 宿主添加 CloudX 网络 adapter（见接入文档版本矩阵）并在 CloudX 后台配置 appKey/unit，使用非模拟器真机验证真实填充、展示、关闭、发奖与 `onAdRevenuePaid`。
- 验证 CloudX 与现有 Pangle/AdMob/MAX 聚合共存时的网络 SDK 版本冲突；无兼容 adapter 时不要强行共存。
- 构建通过、初始化成功、Debugger 能打开均不能替代真实填充/收益验收。

---

## 8. 文档与 Example 改动

### 8.1 文档

| 文件 | 改动 |
|---|---|
| `docs/CLOUDX_IMPLEMENTATION_PLAN.md` | **本文档**：新增，实施进度与验收记录载体 |
| `docs/CLOUDX_INTEGRATION.md` | **新增**：接入指南。包含支持范围、版本矩阵（`cloudx_flutter ^3.13.0`、iOS `CloudXCore 3.13.0`、Android `io.cloudx:sdk 4.13.0`、compileSdk 36/minSdk 23/Kotlin ≥2.1/iOS 13+）、宿主 adapter 版本矩阵与共存冲突警告、初始化/隐私、JSON 示例、收益口径（USD、`*1e6`、estimated vs paid）、事件时序、30s 窗口、watchdog、unit 唯一性、迟到广告丢弃、Debugger、真机验证清单、已核验/未核验边界 |
| `README.md` | 首段平台列表、SDK 版本、分包表、按需接入片段、广告源说明加入 CloudX，并链接上述两个文档 |
| `CHANGELOG.md` | 新增 `Unreleased - 2026-12-01`：新包、Core `AdSource.cloudx`、能力/限制、Example/文档更新 |

### 8.2 Example

| 文件 | 改动 |
|---|---|
| `example/pubspec.yaml` | 增加 `flutter_ad_cloudx: {path: ../packages/flutter_ad_cloudx}` |
| `example/lib/platform_test_config.dart` | `AdTestPlatform` 增加 `cloudx`；`displayName`；`CLOUDX_APP_KEY`、`CLOUDX_INTERSTITIAL_AD_UNIT_ID`、`CLOUDX_REWARDED_AD_UNIT_ID` 缺失校验；`_cloudxConfig`；`selectedAdTestPlatform` 与错误提示 |
| `example/lib/integration_templates.dart` | 增加 `_cloudxAdConfig`（只有 interstitial/rewarded；`common_placements: ['behavior']`，`high_value_placement: 'level_h'`，`open` 用 interstitial） |
| `example/lib/main.dart` | 实例化 `CloudXPlatform(appKey: ..., logEnabled: true)`；调试入口 `showDebugger()`；初始化摘要展示 `sdkVersion` |
| `example/ios/Podfile` | 显式 `pod 'CloudXCore', '3.13.0'` 锁定（`cloudx_flutter` 自身为 `~> 3.13.0`）；注释说明网络 adapter 由宿主按需添加 |
| `example/ios/Runner/Info.plist` | 增加 CloudX Apple attribution ID：`AdNetworkIdentifiers` 与 `SKAdNetworkItems` 各追加 `38qq9uy75s.adattributionkit`，保留已有 ID |
| `example/android/app/build.gradle.kts` | 仅加注释：核心 SDK 由 `cloudx_flutter` 带入；网络 adapter 见文档，不实际添加以避免与 Pangle/AdMob/MAX 版本冲突 |
| `example/README.md` | 增加 CloudX 运行命令与 adapter/真实填充限制说明 |

`example/pubspec.lock`、`example/ios/Podfile.lock` 由 `pub get` / `pod install` 更新。

---

## 9. 实施顺序与进度表

| # | 步骤 | 产出 | 状态 |
|---|---|---|---|
| 0 | 计划落盘 | 本文档 | ✅ 已完成 |
| 1 | Core 扩展 | `AdSource.cloudx` + 断言测试 | ✅ 已完成 |
| 2 | 新包骨架 | pubspec、analysis_options、gateway、event hub | ✅ 已完成 |
| 3 | 平台与适配器 | `CloudXPlatform`、`CloudXFullscreenAdapter`、收益解析 | ✅ 已完成 |
| 4 | 单元/集成测试 | `flutter_ad_cloudx_test.dart` | ✅ 已完成（18 个用例通过） |
| 5 | Example 接入 | 配置、模板、main、Podfile/Info.plist/注释 | ✅ 已完成 |
| 6 | 文档更新 | README、CHANGELOG、`CLOUDX_INTEGRATION.md`、`example/README.md` | ✅ 已完成 |
| 7 | 静态检查与测试 | `pub get`、`format`、`analyze`、`test` | ✅ 已完成 |
| 8 | 构建与验收回填 | Android/iOS 构建、第 12 节记录 | ✅ 已完成 |

**实施顺序说明**：

1. 先完成 Core 增量，保证其他平台无感。
2. 再建立新包与内部 gateway/hub，最后接公共 platform/adapter，便于分层测试。
3. 测试先于 Example 接入，避免 Example 配置错误掩盖适配器问题。
4. Example 与文档完成后统一跑静态分析与构建。
5. 最终 diff 自查确认未触及现有平台逻辑。

---

## 10. 明确不做 / 未验证

- 不做 `open`、`rewarded_interstitial`、`native`、`double_native`、`banner`。
- 不手写 CloudX Android/iOS 原生方法通道。
- 不在 Example 中捆绑 CloudX 网络 adapter，不做真实填充验证。
- 不引入 CloudX Trusted Arbiter、自定义 extra parameter、服务端竞价等高级能力。
- 不 bump 现有包版本、不打 tag。
- 真实收益/填充、CloudX 后台配置、宿主隐私合规状态需在宿主/真机阶段闭环。

---

## 11. 回滚

删除 `packages/flutter_ad_cloudx`、`docs/CLOUDX_IMPLEMENTATION_PLAN.md`、`docs/CLOUDX_INTEGRATION.md`；回退 Core `AdSource.cloudx`、Example pubspec/lock/配置/README/CHANGELOG 改动。无数据迁移、无原生项目结构变更，回滚不影响现有平台。

---

## 12. 验收记录（实施时回填）

> 规则：每条记录写明命令、环境、结果。构建通过不能替代真机填充/收益验收；失败或未执行必须写「未通过 / 未执行」及原因。

### 12.1 静态分析与单测

| 命令 | 环境 | 结果 | 备注 |
|---|---|---|---|
| `cd packages/flutter_ad_cloudx && flutter pub get` | Flutter 3.47.2 / Dart 3.13.2 | ✅ 通过 | 解析 `cloudx_flutter 3.13.0` |
| `flutter analyze`（新包） | 同上 | ✅ 通过 | No issues found |
| `flutter test`（新包） | 同上 | ✅ 通过 | 18 个用例全部通过 |
| `cd packages/flutter_ad_core && flutter test` | 同上 | ✅ 通过 | 14 个用例全部通过；新增 `AdSource.cloudx` 断言 |
| `cd example && flutter analyze` | 同上 | ✅ 通过 | No issues found |

### 12.2 构建

| 命令 | 环境 | 结果 | 备注 |
|---|---|---|---|
| `flutter build apk --debug ...` | Android SDK / JDK 17 / Gradle 8.14.0 | ✅ 通过 | `build/app/outputs/flutter-apk/app-debug.apk`；仅 Flutter 升级提醒，无 CloudX 相关错误 |
| `flutter build apk --release ...` | 同上（`minifyEnabled true` + R8） | ✅ 通过 | `app-release.apk` 72.8MB；验证 CloudX AAR consumer rules 在压缩构建下可用 |
| `pod install`（example/ios） | CocoaPods 1.16.2 | ✅ 通过 | 17 个 Podfile 依赖 / 27 个 Pods；新增 `CloudXCore 3.13.0` |
| `flutter build ios --no-codesign --debug ...` | Xcode 27.2 | ✅ 通过 | `build/ios/iphoneos/Runner.app`；仅 SPM/arm64 提示，无 CloudX 相关错误 |
| `flutter build ios --no-codesign --release ...` | 同上 | ✅ 通过 | `build/ios/iphoneos/Runner.app` 111.1MB；仅 SPM/arm64 提示 |

### 12.3 已核验 / 未验证边界

| 项目 | 状态 | 说明 |
|---|---|---|
| Dart 静态分析 | ✅ 已核验 | 新包与 Example 均 No issues found |
| 单元/集成测试 | ✅ 已核验 | 新包 18 个用例、Core 14 个用例通过 |
| Android 构建 | ✅ 已核验 | CloudX debug + release（R8）APK 均构建通过 |
| iOS 构建 | ✅ 已核验 | `pod install`、iOS debug 与 release 构建均通过 |
| CloudX 初始化 | 未验证 | 需真实 appKey |
| 真实广告填充 | 未验证 | 需宿主网络 adapter + CloudX 后台 |
| 真实收益回调 | 未验证 | 需真机 + 已填充广告 |
| 激励发奖 | 未验证 | 需真机 + 激励广告 |
| 与 Pangle/AdMob/MAX 网络 SDK 共存 | 未验证 | 需宿主 adapter 版本矩阵核验 |

---

## 审查后实现修订

本节记录初版实施后的行为调整。接入示例以 [CloudX 接入指南](CLOUDX_INTEGRATION.md) 为准。

- 加载等待超时或取消后，旧请求继续占用 unit 直到原生上报终态。只有原请求的迟到结果可以回填 Core。无归属回调不会销毁可用库存。
- 每次展示在 CloudX tracking placement 加入唯一标记，关闭后的收益上下文与补载库存独立保存。重复使用 unit 时，归属不明的展示回调丢弃并写诊断日志。
- 缺少 hidden 时，宿主确认原生界面已退出后可调用 `recoverDismissedShow()` 结束该次展示并触发补载。缺少原生退出信号时依然保持展示互斥。
- Example 的 CloudX 配置只包含 `behavior` 插屏与 `level_h` 激励。

## 13. 参考

- Pangle 接入指南：[PANGLE_INTEGRATION.md](PANGLE_INTEGRATION.md)
- Pangle 实施计划：[implementation_plan.md](implementation_plan.md)
- CloudX 官方 Flutter SDK：`cloudx_flutter 3.13.0`
- CloudX 官方文档：<https://docs.cloudx.io/>
