# flutter_ad_plugin

一组由 JSON 配置驱动的 Flutter 广告包，支持 AdMob、AppLovin MAX、TopOn、Pangle 和 CloudX。Core 负责广告的加载、缓存、瀑布流、全屏展示策略、冷却控制、事件归因和资源释放；业务配置、Native UI、页面布局和埋点平台由宿主应用负责。

当前分包版本：`0.3.1`

Dart SDK：`^3.10.0`

AdMob Flutter SDK：`google_mobile_ads ^9.2.0`
MAX Flutter SDK：`applovin_max ^4.6.4`
TopOn Flutter SDK：官方 `secmtp_sdk 1.0.18`
Pangle Mediation SDK：iOS `Ads-Global-M 8.5.6.2` / Android `com.pangle.global:pag-sdk-m:8.5.6.0`（支持 `open`、`interstitial`、`rewarded`）
CloudX Flutter SDK：`cloudx_flutter ^3.13.0`（iOS `CloudXCore 3.13.0` / Android `io.cloudx:sdk 4.13.0`，支持 `interstitial`、`rewarded`；接入详情见 [CLOUDX_INTEGRATION.md](docs/CLOUDX_INTEGRATION.md)）

## 能力与边界

插件提供：

- 开屏、插屏、激励、插页式激励、Native、双 Native 和 Banner。
- 动态 `PlacementType`，新增广告位不需要修改插件枚举。
- JSON 配置、按权重执行的瀑布流和同广告位多 ID 缓存。
- `level_h` 公共高价库存与 `behavior`、`behavior2` 公共全屏库存。
- 全屏广告统一互斥和 `ad_cd` 冷却。
- `eventName` 全链路事件归因。
- Native 多场景独立缓存，通过 `cacheId` 隔离。
- 加载超时、取消、晚到广告释放和插件销毁清理。

### 平台功能与原生调试

| 平台 | 全屏广告 | 内嵌广告 | 初始化后的调试方法 |
| --- | --- | --- | --- |
| AdMob | 开屏、插屏、激励、激励插屏 | Banner、Native | `openAdInspector()` |
| AppLovin MAX | 开屏、插屏、激励 | Banner、MREC、Native | `await showMediationDebugger()` |
| TopOn | 开屏、插屏、激励 | Banner、Native | `await showDebugger()` |
| Pangle | 开屏、插屏、激励 | | `await showDebugger()` |
| CloudX | 插屏、激励 | | `await showDebugger()` |

运行 demo 一次即可进入五个平台的调试入口。测试设备、平台凭据和 iOS 套件开关见 [demo 运行说明](example/README.md)。

宿主应用负责：

- 提供本地或远程 JSON 配置。
- 实现 `AdEventReporter` 并接入业务埋点平台。
- 监听前后台生命周期并决定冷启动、热启动展示时机。
- 用 AdMob Native 时，在 Android／iOS 注册 Native Factory 并实现对应视图。
- 决定普通 Native、双 Native 和 Banner 在页面中的布局。

插件不会自动刷新 Native 或 Banner。Banner 是否自动刷新由 AdMob 后台配置决定；Native 如需刷新，由业务方重新调用加载接口。

## 整体架构

[查看交互式架构图文件](plugin-architecture.html)。在 GitHub 文件页选择下载，再用浏览器打开 HTML，即可缩放、切换主题和查看节点详情。

```mermaid
flowchart LR
  subgraph Host[宿主应用]
    App[业务页面与生命周期]
    Repo[AdConfigRepository]
    Reporter[AdEventReporter<br/>非 EventBus]
    BusinessBus[业务 EventBus<br/>可选]
    Policy[PlacementPolicy]
  end

  subgraph Plugin[flutter_ad_core]
    API[AdPlugin]
    Loader[AdLoaderService]
    Presenter[AdPresenter]
    Guard[AdDisplayGuard]
    Cache[AdCacheService]
    Registry[AdAdapterRegistry]
    Mapper[AdEventMapper]
    Widgets[AdPlugin.nativeWidget / bannerWidget]
  end

  subgraph Platform[广告平台层]
    Adapters[AdMob Adapters]
    SDK[Google Mobile Ads SDK]
  end

  App -->|同步方法调用 + Future 返回| API
  Repo -->|Future getConfig 拉取| API
  Policy -->|构造参数注入| API
  API -->|直接方法调用| Loader
  API -->|直接方法调用| Presenter
  API -->|同步 Widget 工厂| Widgets
  Loader -->|直接读写内存| Cache
  Loader -->|source + type 查询| Registry
  Presenter -->|Future canShow| Guard
  Presenter -->|直接读写内存| Cache
  Presenter -->|异步补载调用| Loader
  Presenter -->|source + type 查询| Registry
  Registry -->|持有实例引用| Adapters
  Adapters -->|google_mobile_ads API| SDK
  Adapters -->|onCallback 函数回调| Mapper
  Mapper -->|Future report 直接调用| Reporter
  Reporter -.->|宿主内部 publish| BusinessBus
```

组件职责：

| 组件 | 职责 |
|---|---|
| `AdPlugin` | 对外入口、依赖装配和实例生命周期 |
| `AdLoaderService` | 广告位解析、瀑布流、加载去重、超时和补载 |
| `AdPresenter` | 库存选择、高价替换、单次/双轮展示和结果组装 |
| `AdDisplayGuard` | 全屏互斥和 `ad_cd` 冷却 |
| `AdCacheService` | 按 placement/cacheId 保存广告及事件归因 |
| `AdAdapterRegistry` | 按 `source + type` 查找平台 Adapter |
| `AdEventMapper` | 将 SDK 原始回调转换为统一 `AdEvent` |
| `AdPlugin.nativeWidget()` / `bannerWidget()` | 由对应适配器构建广告 Widget |

### 层间通信方式

| 调用方向 | 通信方式 | 是否 EventBus |
|---|---|---|
| 宿主 -> `AdPlugin` | 直接方法调用；异步操作通过 `Future` 返回 | 否 |
| `AdPlugin` -> Loader/Presenter | 构造函数依赖注入后的直接调用 | 否 |
| Loader/Presenter -> `AdConfigRepository` | `Future<AdConfig>` 拉取配置 | 否 |
| Loader/Presenter -> Cache/Guard/Registry | 实例方法调用，共享当前插件实例内的内存状态 | 否 |
| Adapter -> Loader/Presenter | `AdLoadResult` / `AdShowResult` Future，加 `onCallback` 生命周期回调 | 否 |
| Loader/Presenter -> `AdEventMapper` | 同步转换 `AdRawCallback -> AdEvent` | 否 |
| Loader/Presenter -> `AdEventReporter` | 调用宿主注入的 `Future<void> report(AdEvent)` | 否 |

当前架构刻意不使用全局 EventBus。广告事件由当前 `AdPlugin` 实例沿显式回调链路上报，避免跨实例串事件、隐式订阅生命周期和未注销监听造成的泄漏。宿主如果已经有 EventBus，可以在自己的 `AdEventReporter.report()` 中把 `AdEvent` 发布到业务 EventBus；插件不直接依赖具体 EventBus 实现。

```dart
class BusinessAdEventReporter implements AdEventReporter {
  BusinessAdEventReporter(this.eventBus);

  final BusinessEventBus eventBus;

  @override
  Future<void> report(AdEvent event) async {
    eventBus.publish(event);
  }
}
```

加载和展示的主路径：

```mermaid
sequenceDiagram
  participant App as 宿主
  participant API as AdPlugin
  participant Loader as AdLoaderService
  participant Cache as AdCacheService
  participant Adapter as AdMob Adapter
  participant Presenter as AdPresenter
  participant Guard as AdDisplayGuard
  participant Mapper as AdEventMapper
  participant Reporter as AdEventReporter

  App->>API: preload(placement, eventName)
  API->>Loader: preload
  Loader->>Adapter: load(unit, timeout)
  Adapter-->>Loader: onCallback(AdRawCallback)
  Loader->>Mapper: map(rawCallback, attribution)
  Mapper-->>Loader: AdEvent
  Loader->>Reporter: report(AdEvent)
  Adapter-->>Loader: AdLoadResult
  Loader->>Cache: commitSlots
  Loader-->>API: bool
  API-->>App: 加载结果

  App->>API: show(placement, eventName)
  API->>Presenter: show
  Presenter->>Guard: canShow
  Guard-->>Presenter: allowed / errorReason
  Presenter->>Cache: level_h / 业务库存
  Presenter->>Adapter: show(cached ad)
  Adapter-->>Presenter: onCallback(AdRawCallback)
  Presenter->>Mapper: map(rawCallback, attribution)
  Mapper-->>Presenter: AdEvent
  Presenter->>Reporter: report(AdEvent)
  Adapter-->>Presenter: AdShowResult（关闭或失败）
  Presenter->>Loader: 异步补载已消费库存
  Presenter-->>API: AdShowResult
  API-->>App: AdShowResult
```

## Native UI 边界

```mermaid
flowchart TB
  subgraph PluginSide[插件负责]
    NativeAdapter[Native Inline Adapters]
    FactoryId[Factory ID 约定]
    FlutterBridge[AdPlugin.nativeWidget]
  end

  subgraph HostSide[宿主负责]
    AndroidFactory[Android NativeAdFactory + XML]
    IOSFactory[iOS FLTNativeAdFactory + UIView]
    BusinessLayout[普通/双 Native 页面布局]
  end

  NativeAdapter --> FactoryId
  FactoryId -->|homeListTile / fullScreenNative| AndroidFactory
  FactoryId -->|homeListTile / fullScreenNative| IOSFactory
  NativeAdapter --> FlutterBridge
  FlutterBridge --> BusinessLayout
```

插件产物不包含具体 Native Factory、平台布局资源或业务弹窗。Example 只是宿主实现参考，业务方可以保持默认 Factory ID，也可以通过 JSON `factory_id` 使用自己的 ID。

## 安装

本仓库采用解耦子包架构，宿主项目可**按需引入**所需广告平台（例如只接 AdMob + MAX 时，无需打包 TopOn 或 Pangle 原生 SDK）：

| 分包 | 路径 | 说明 |
|---|---|---|
| `flutter_ad_core` | `packages/flutter_ad_core` | 核心编排引擎（零广告 SDK 依赖） |
| `flutter_ad_admob` | `packages/flutter_ad_admob` | AdMob 适配器（`google_mobile_ads ^9.2.0`） |
| `flutter_ad_max` | `packages/flutter_ad_max` | AppLovin MAX 适配器（`applovin_max ^4.6.4`） |
| `flutter_ad_topon` | `packages/flutter_ad_topon` | TopOn 适配器（官方 `secmtp_sdk 1.0.18`） |
| `flutter_ad_pangle` | `packages/flutter_ad_pangle` | Pangle 聚合适配器（iOS `Ads-Global-M 8.5.6.2` / Android `pag-sdk-m:8.5.6.0`，仅 `open`/`interstitial`/`rewarded`；接入详情见 [PANGLE_INTEGRATION.md](docs/PANGLE_INTEGRATION.md)） |
| `flutter_ad_cloudx` | `packages/flutter_ad_cloudx` | CloudX 适配器（`cloudx_flutter ^3.13.0`，仅 `interstitial`/`rewarded`；接入详情见 [CLOUDX_INTEGRATION.md](docs/CLOUDX_INTEGRATION.md)） |

### 按需接入（以 AdMob + MAX 为例）

> **提示**：`flutter_ad_admob`、`flutter_ad_max`、`flutter_ad_topon`、`flutter_ad_pangle` 和 `flutter_ad_cloudx` 会自动间接依赖并导出 `flutter_ad_core`，宿主工程可只声明需要的平台包，并让它们使用同一个 Git tag。

```yaml
dependencies:
  # AdMob 适配器（自动包含 flutter_ad_core 与 google_mobile_ads）
  flutter_ad_admob:
    git:
      url: https://github.com/yanmingLiu/flutter_ad_plugin.git
      path: packages/flutter_ad_admob
      ref: v0.3.1

  # AppLovin MAX 适配器（自动包含 flutter_ad_core 与 applovin_max）
  flutter_ad_max:
    git:
      url: https://github.com/yanmingLiu/flutter_ad_plugin.git
      path: packages/flutter_ad_max
      ref: v0.3.1

  # 如需 TopOn (secmtp_sdk)，按需取消注释：
  # flutter_ad_topon:
  #   git:
  #     url: https://github.com/yanmingLiu/flutter_ad_plugin.git
  #     path: packages/flutter_ad_topon
  #     ref: v0.3.1

  # 如需 Pangle Mediation (Ads-Global-M / pag-sdk-m)，按需取消注释：
  # flutter_ad_pangle:
  #   git:
  #     url: https://github.com/yanmingLiu/flutter_ad_plugin.git
  #     path: packages/flutter_ad_pangle
  #     ref: v0.3.1
  # 如需 CloudX (cloudx_flutter)，按需取消注释：
  # flutter_ad_cloudx:
  #   git:
  #     url: https://github.com/yanmingLiu/flutter_ad_plugin.git
  #     path: packages/flutter_ad_cloudx
  #     ref: v0.3.1
```

如果宿主要直接 import `package:flutter_ad_core/flutter_ad_core.dart`，请显式声明 Core。使用与平台包一致的 `git.url`，将 `git.path` 设为 `packages/flutter_ad_core`，并把 Core 的 `git.ref` 设为 tag 对应的完整 commit SHA。Pub 会按解析后的 commit 引用平台包的同仓库相对依赖。

```shell
git ls-remote https://github.com/yanmingLiu/flutter_ad_plugin.git 'refs/tags/v0.3.1^{}'
```

TopOn 的 `AdUnitConfig.options` 使用 `sceneID` 传场景 ID，SDK 加载参数放进 `extraMap`。Banner 尺寸用 `ATCommon.getAdSizeKey()` 和 `ATBannerManager.createLoadBannerAdSize()` 设置。原生广告的尺寸与自适应高度分别用 `ATCommon.getAdSizeKey()` 和 `ATNativeManager.isAdaptiveHeight()` 设置。已使用 `scene_id`、`sceneId` 或 `extra_map` 的配置需要改用对应的新字段，顶层尺寸及自适应参数需要移入 `extraMap`。

### 从根包迁移

移除旧的 `flutter_ad_plugin` 依赖，为使用到的广告平台声明上面的分包依赖。
`AdPlugin` 和公共类型可从已安装的适配器入口导入，也可从显式依赖的
`package:flutter_ad_core/flutter_ad_core.dart` 导入。各平台类从自己的包导入。


---

## 广告源 (Mediation Networks) 集成说明

> **重要原则**：AdMob / MAX / TopOn / Pangle / CloudX 的各聚合广告源（如 Meta, Mintegral, Moloco, Unity, Vungle, InMobi 等）属于原生依赖，**均在宿主 App 原生层按需配置**，插件层不写死捆绑，避免所有项目强制背负不需要的 SDK 包体积和隐私权限。
>
> **TopOn 接入**：`flutter_ad_topon` 使用官方 `secmtp_sdk`，并声明双端 Native Core。当前官方 iOS podspec 缺少依赖声明，宿主需在现有 `post_install` 中调用插件提供的兼容函数。[TopOn iOS 配置](example/README.md#topon-ios)
>
> **TopOn 调试工具**：SDK 初始化后调用 `TopOnPlatform.showDebugger()`。Android Debug 自动接入 Debug UI，iOS 用 `ENABLE_TOPON_DEBUG_UI=1 pod install` 按需安装。iOS 宿主若需要请求 IDFA，可配置 `NSUserTrackingUsageDescription`。

> **CloudX 接入指南**：CloudX 核心版本、网络 adapter 版本矩阵、与 Pangle/AdMob/MAX 的 SDK 版本冲突、隐私/收益口径与真机验证边界，请参阅 [docs/CLOUDX_INTEGRATION.md](docs/CLOUDX_INTEGRATION.md)。
>
> **Pangle 接入指南**：Core SDK、原生调试套件、宿主选配广告源时的 SDK 冲突及真机验证，见 [PANGLE_INTEGRATION.md](docs/PANGLE_INTEGRATION.md)。

### Android 与 iOS 宿主配置

平台插件负责解析各自的核心 SDK。宿主按所选平台填写应用凭据，例如 Android
`AndroidManifest.xml` 的 `com.google.android.gms.ads.APPLICATION_ID` 和 iOS
`Info.plist` 的 `GADApplicationIdentifier`。AppLovin MAX 的 SDK Key 通过
`MaxPlatform(sdkKey: ...)` 传入。

当宿主需要给某个聚合平台添加第三方广告源时，再按该平台的接入文档配置宿主依赖。
同时使用多个平台插件时，先核对各自原生 SDK 与宿主选配适配器的兼容版本。

## 快速接入

以下使用 AdMob 分包。加载 AdMob 原生广告前，宿主需要注册对应的 Native Factory。

调试时可通过 `AdmobPlatform(testDeviceIds: ['GOOGLE_TEST_DEVICE_ID'])` 注册 SDK 日志中的测试设备 ID。插件会在初始化前设置这些 ID。

```dart
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_ad_admob/flutter_ad_admob.dart';

late final AdPlugin adPlugin;

Future<void> initializeAds() async {
  adPlugin = AdPlugin(
    config: adConfigJson,
    platforms: [AdmobPlatform()],
    onEvent: (event) => analytics.report(event),
    onAdNotReady: (event) {
      // 宿主按自己的 UI 体系提示用户。
    },
    verboseLogging: true,
  );

  await adPlugin.init();

  // 等待所有指定广告位完成本轮加载。
  await adPlugin.preloadPlacements(
    const [
      PlacementType('open'),
      PlacementType('behavior'),
      PlacementType('behavior2'),
      PlacementType('home'),
      PlacementType('play_middle'),
      PlacementType('bottom_banner'),
    ],
    eventName: 'cold_start',
  );
}

Future<AdShowResult> showColdOpen(BuildContext context) {
  return adPlugin.show(
    const PlacementType('open'),
    context: context,
    eventName: 'open_cold',
  );
}
```

如果冷启动不希望等待全部广告，可以由业务方显式后台执行：

```dart
unawaited(
  adPlugin.preloadPlacements(
    coldStartPlacements,
    eventName: 'cold_start',
  ),
);
```

此时 fire-and-forget 是宿主的调用方式，不是 `preloadPlacements()` 自身的返回语义。

## JSON 配置

### 完整示例

```dart
final adConfigJson = <String, dynamic>{
  'ad_cd': 30,
  'load_timeout': 7,
  'rewarded_load_timeout': 20,
  'common_placements': ['behavior', 'behavior2'],
  'high_value_placement': 'level_h',
  'open': [
    {'source': 'admob', 'weight': 4, 'type': 'native', 'ad_id': ids.native},
    {'source': 'admob', 'weight': 3, 'type': 'open', 'ad_id': ids.open},
    {
      'source': 'admob',
      'weight': 2,
      'type': 'interstitial',
      'ad_id': ids.interstitial,
    },
    {'source': 'admob', 'weight': 1, 'type': 'rewarded', 'ad_id': ids.rewarded},
  ],
  'home': [
    {'source': 'admob', 'weight': 1, 'type': 'native', 'ad_id': ids.native},
  ],
  'behavior': [
    {
      'ad_source': 'admob',
      'ad_weight': 1,
      'ad_type': 'interstitial',
      'ad_id': ids.interstitial,
    },
  ],
  'behavior2': [
    {'ad_source': 'admob', 'ad_weight': 1, 'ad_type': 'native', 'ad_id': ids.native},
  ],
  'level_h': [
    {
      'ad_source': 'admob',
      'ad_weight': 1,
      'ad_type': 'rewarded_interstitial',
      'ad_id': ids.rewardedInterstitial,
    },
  ],
  'play_middle': [
    {
      'ad_source': 'admob',
      'ad_weight': 2,
      'ad_type': 'interstitial',
      'ad_id': ids.interstitial,
    },
    {
      'ad_source': 'admob',
      'ad_weight': 1,
      'ad_type': 'double_native',
      'ad_id': ids.native,
      'ad_id2': ids.nativeVideo,
    },
  ],
  'bottom_banner': [
    {
      'ad_source': 'admob',
      'ad_weight': 1,
      'ad_type': 'banner',
      'ad_id': ids.banner,
      'banner_mode': 'global',
    },
  ],
};
```

### 顶层字段

| 字段 | 默认值 | 说明 |
|---|---:|---|
| `ad_cd` | `30` | 所有全屏广告共享的展示冷却，单位秒 |
| `load_timeout` | `7` | 普通广告单元加载超时，单位秒 |
| `rewarded_load_timeout` | `load_timeout` | `rewarded` 和 `rewarded_interstitial` 加载超时 |
| `common_placements` | `behavior, behavior2` | 非 `open` 全屏业务共用库存；前两个也用于双轮展示 |
| `high_value_placement` | 存在 `level_h` 时为 `level_h` | 公共高价全屏库存 |

### 广告单元字段

| 字段 | 别名 | 说明 |
|---|---|---|
| `source` | `ad_source` | 广告源，内置实现为 `admob` |
| `type` | `ad_type` | `open`、`interstitial`、`rewarded`、`rewarded_interstitial`、`native`、`double_native`、`banner` |
| `weight` | `ad_weight` | 权重越大越优先尝试 |
| `id` | `ad_id` | 广告单元 ID |
| `id2` | `ad_id2` | 第二个广告单元 ID |
| `id3...` | - | 更多编号 ID，按数字顺序解析 |
| `ids` | - | 广告单元 ID 数组 |
| `load_timeout` | - | 覆盖当前广告单元的加载超时 |
| `template_type` | - | 解析并保存在 `AdUnitConfig`；具体 UI 是否使用由宿主 Factory 决定 |
| `factory_id` | - | 覆盖宿主注册的 Native Factory ID |
| `banner_mode` | - | 解析并保存的业务标记；插件当前不据此自动刷新或切换生命周期 |

`id`、`id2`、`id3...` 和 `ids` 会展开为多个缓存槽位。

## 初始化与生命周期

`AdPlugin` 接收初始 JSON 配置 `config` 和需要初始化的 `platforms`。
需要远程更新时，通过 `configLoader` 提供配置加载函数。
通过 `onEvent` 接收广告事件，通过 `onAdNotReady` 接收无广告提示。

`init()` 的行为：

- 并发调用共享同一个初始化 Future。
- 已成功初始化后再次调用直接返回。
- 初始化失败后允许再次调用重试。
- `dispose()` 后实例不可重新初始化。

应用不再使用插件时必须释放：

```dart
await adPlugin.dispose();
```

`dispose()` 会取消加载、释放所有缓存广告并清理展示状态。加载取消后晚到的 SDK 广告也会被释放。


## API

| API | 返回值 | 语义 |
|---|---|---|
| `init()` | `Future<void>` | 等待 SDK 和配置初始化 |
| `preload()` | `Future<bool>` | 等待单个全屏加载链路结束 |
| `preloadPlacements()` | `Future<void>` | 等待所有指定广告位加载结束 |
| `show()` | `Future<AdShowResult>` | 等待广告关闭或展示失败 |
| `showSequence()` | `Future<AdSequenceShowResult>` | 等待双轮展示结束并返回每轮结果 |
| `loadNative()` | `Future<bool>` | 等待 Native 加载结束 |
| `getNativeAd()` | `Object?` | 获取一个 Native 缓存并更新展示归因 |
| `getNativeAds()` | `List<Object>` | 获取多个 Native 缓存并更新展示归因 |
| `loadBanner()` | `Future<bool>` | 等待 Banner 加载结束 |
| `getBannerAd()` | `Object?` | 获取一个 Banner 缓存并更新展示归因 |
| `getBannerAds()` | `List<Object>` | 获取多个 Banner 缓存并更新展示归因 |
| `disposeNativeAd()` | `void` | 释放指定 Native 缓存 |
| `disposeBannerAd()` | `void` | 释放指定 Banner 缓存 |

除 `init()` 外，所有公开操作都要求插件已初始化，否则抛出 `StateError`。

## 全屏广告

### 单次展示

```dart
final result = await adPlugin.show(
  const PlacementType('message'),
  context: context,
  eventName: 'message_show',
);

if (result.shown) {
  debugPrint(
    '实际广告位=${result.shownPlacement?.name} '
    '类型=${result.type?.name} id=${result.adUnitId}',
  );
} else {
  debugPrint('展示失败=${result.errorReason}');
}
```

`AdShowResult` 包含 `shown`、`requestedPlacement`、`shownPlacement`、`source`、`type`、`adUnitId`、`errorReason` 和 `error`。

常见 `errorReason`：

| 值 | 含义 |
|---|---|
| `no_cache` | 没有可展示缓存，插件同时发起补载 |
| `in_cd` | 仍在全屏广告冷却时间内 |
| `unsupported_fullscreen_adapter` | 缓存槽位对应的适配器未实现 `FullscreenAdAdapter` |
| `show_failed` | SDK 或宿主展示失败 |

### 库存选择

调用 `show(requestedPlacement)` 时：

- `open`：按 `high_value_placement -> open` 选择缓存。
- 其他全屏广告位：按 `high_value_placement -> common_placements` 中第一个有效广告位选择缓存，通常是 `level_h -> behavior`。
- 没有配置有效公共广告位时，才回退到请求广告位自身库存。

因此 `show(message)` 通常会消费 `level_h` 或 `behavior`，但 `requestedPlacement` 仍为 `message`。日志和事件中的 `placement` 表示实际缓存广告位，`requestedPlacement` 表示业务请求广告位。

所有全屏类型，包括 Native 全屏广告，都执行同一个 `ad_cd` 和全屏互斥检查。无缓存或 CD 拦截时会上报 `showFail`。

### 双轮展示

```dart
final sequence = await adPlugin.showSequence(
  const PlacementType('behavior'),
  context: context,
  eventName: 'behavior_sequence_show',
);

debugPrint('是否至少展示一次=${sequence.shown}');
debugPrint('成功数量=${sequence.shownCount}');
for (final result in sequence.results) {
  debugPrint('${result.shownPlacement?.name} ${result.type?.name}');
}
```

`showSequence()` 按 `common_placements` 的顺序取前两个不同且已配置的广告位。
不足两个时退化为单次 `show()`。双轮共用一次 CD 和互斥检查。首轮优先尝试高价值缓存，
其次使用首个有缓存的公共广告位。首轮成功后才可能展示第二轮，继续消费当时已就绪
的高价值或另一公共广告位缓存。如果开始时两个公共广告位都没有缓存，本次最多
展示一个高价值广告。序列结束后 Core 异步补载。

若业务需要按首条实际展示的格式选择另一套广告位，或为两轮设置不同的
`extras`，可在宿主编排。首条通过 `show()` 展示，追加位可使用独立的
`AdLoaderService`、缓存与 `AdPresenter`，由宿主统一管理整组的 CD 和互斥。
复用同一 SDK 适配器时，检查同一原生广告位的并发加载限制。

## Native 广告

### 插件与宿主边界

插件不包含 Native Factory、Android XML、iOS Native View 或全屏弹窗样式，只约定默认 Factory ID：

| 场景 | 默认 Factory ID |
|---|---|
| 普通 Native | `homeListTile` |
| 全屏 Native | `fullScreenNative` |

宿主可以通过 JSON `factory_id` 使用其他 ID。配置 ID 必须和当前 Flutter Engine 上注册的 ID 完全一致。

Example 提供完整参考实现：

- `example/ios/Runner/HomeNativeAdFactory.swift`
- `example/ios/Runner/FullScreenNativeAdFactory.swift`
- `example/ios/Runner/AppDelegate.swift`
- `example/android/app/src/main/kotlin/com/example/flutter_ad_plugin_example/`
- `example/android/app/src/main/res/layout/`

### iOS 注册

```swift
import Flutter
import google_mobile_ads
import UIKit

@main
@objc class AppDelegate: FlutterAppDelegate {
  private var homeFactory: HomeNativeAdFactory?
  private var fullscreenFactory: FullScreenNativeAdFactory?

  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    GeneratedPluginRegistrant.register(with: self)
    let home = HomeNativeAdFactory()
    let fullscreen = FullScreenNativeAdFactory()
    homeFactory = home
    fullscreenFactory = fullscreen
    FLTGoogleMobileAdsPlugin.registerNativeAdFactory(
      self, factoryId: "homeListTile", nativeAdFactory: home
    )
    FLTGoogleMobileAdsPlugin.registerNativeAdFactory(
      self, factoryId: "fullScreenNative", nativeAdFactory: fullscreen
    )
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  override func applicationWillTerminate(_ application: UIApplication) {
    FLTGoogleMobileAdsPlugin.unregisterNativeAdFactory(
      self, factoryId: "homeListTile"
    )
    FLTGoogleMobileAdsPlugin.unregisterNativeAdFactory(
      self, factoryId: "fullScreenNative"
    )
    homeFactory = nil
    fullscreenFactory = nil
  }
}
```

CocoaPods 和 Swift Package Manager 使用相同的运行时注册方式。Factory 类必须属于宿主 Runner target；仅把 Swift 文件放进目录但没有加入 target，运行时仍会报找不到 Factory。

### Android 注册

```kotlin
class MainActivity : FlutterActivity() {
    private var homeFactory: HomeNativeAdFactory? = null
    private var fullscreenFactory: FullScreenNativeAdFactory? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        homeFactory = HomeNativeAdFactory(this)
        fullscreenFactory = FullScreenNativeAdFactory(this)
        GoogleMobileAdsPlugin.registerNativeAdFactory(
            flutterEngine, "homeListTile", homeFactory
        )
        GoogleMobileAdsPlugin.registerNativeAdFactory(
            flutterEngine, "fullScreenNative", fullscreenFactory
        )
    }

    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        GoogleMobileAdsPlugin.unregisterNativeAdFactory(
            flutterEngine, "homeListTile"
        )
        GoogleMobileAdsPlugin.unregisterNativeAdFactory(
            flutterEngine, "fullScreenNative"
        )
        homeFactory = null
        fullscreenFactory = null
        super.cleanUpFlutterEngine(flutterEngine)
    }
}
```

### 普通 Native 与多场景缓存

```dart
const home = PlacementType('home');

await adPlugin.loadNative(
  home,
  cacheId: 'home_feed',
  eventName: 'cold_start',
);

final ad = adPlugin.getNativeAd(
  home,
  cacheId: 'home_feed',
  eventName: 'home_feed_show',
);

if (ad != null) {
  final widget = adPlugin.nativeWidget(ad, height: 280);
}

adPlugin.disposeNativeAd(home, cacheId: 'home_feed');
```

不同 `cacheId` 拥有独立缓存。销毁 `home_feed` 不会影响 `home_following` 或 `home_profile`。

### 双 Native

```dart
await adPlugin.loadNative(
  const PlacementType('play_middle'),
  cacheId: 'article_1',
  eventName: 'play_middle_load',
);

final ads = adPlugin.getNativeAds(
  const PlacementType('play_middle'),
  cacheId: 'article_1',
  count: 2,
  eventName: 'play_middle_show',
);
```

`double_native` 的两个 ID 必须全部加载成功才会进入缓存。任意一个失败时，插件释放已加载的半组广告并返回失败。双 Native 的方向、尺寸和间距属于业务 UI；Example 的 `DualNativeAdView` 展示了如何组合两个 `nativeWidget()`。

## Banner

```dart
const placement = PlacementType('bottom_banner');

await adPlugin.loadBanner(placement, eventName: 'home_load');
final ad = adPlugin.getBannerAd(
  placement,
  eventName: 'home_bottom_show',
);

if (ad != null) {
  final widget = adPlugin.bannerWidget(ad);
}

adPlugin.disposeBannerAd(placement);
```

`getBannerAd()` 会在返回广告前更新事件归因。插件不创建 Banner 刷新定时器，不需要 `refresh_minutes`；刷新策略由 AdMob 后台或业务方控制。

## PlacementPolicy

展示策略不从 JSON 解析，由宿主按需注入：

```dart
Map<PlacementType, PlacementPolicy> buildPlacementPolicies() {
  return {
    const PlacementType('custom_fullscreen_native'): const PlacementPolicy(
      isFullscreen: true,
      showNotReadyToast: true,
      notReadyMsg: 'Ad is still loading.',
      allowedTypes: {AdType.native},
    ),
  };
}
```

| 字段 | 默认值 | 说明 |
|---|---|---|
| `isFullscreen` | 根据配置推导 | 是否进入全屏展示链路 |
| `showNotReadyToast` | `false` | 无缓存时是否调用 `onAdNotReady` |
| `notReadyMsg` | 插件默认文案 | 传给宿主的建议文案 |
| `allowedTypes` | 根据 `isFullscreen` 推导 | 当前广告位允许的类型 |

默认推导：

- 包含 `open`、`interstitial`、`rewarded` 或 `rewarded_interstitial` 时为全屏。
- `common_placements` 和 `high_value_placement` 即使配置为 `native`，也按全屏处理。
- 全屏广告位允许全屏类型和 Native；普通广告位允许 Native 和 Banner。

## 事件与日志

`eventName` 是业务场景名，例如 `cold_start`、`open_hot`、`home_feed_show`。插件不会拼接或改写该值。

```dart
class MyAdEventReporter implements AdEventReporter {
  @override
  Future<void> report(AdEvent event) async {
    final params = event.toJson();
    // await analytics.logEvent(name: 'ad_event', parameters: params);
  }
}
```

`AdEvent` 主要字段：

| 字段 | 说明 |
|---|---|
| `eventType` | 加载、展示、点击、关闭、收益等事件类型 |
| `requestedPlacement` | 发起展示的业务广告位 |
| `placement` | 实际加载或消费缓存的广告位 |
| `eventName` | 宿主传入的业务场景名 |
| `adType` / `source` / `adUnitId` | 广告元数据 |
| `errorCode` / `errorReason` | 失败信息 |
| `revenue` / `currency` / `network` | 收益和广告网络信息 |

事件类型包括 `loadRequested`、`loadSucceeded`、`loadFailed`、`show`、`showSuccess`、`showFail`、`clicked`、`income` 和 `close`。

默认日志只输出失败事件。设置 `verboseLogging: true` 后输出完整生命周期和展示选择诊断。日志 placement 列表示实际缓存广告位，发生替换时追加 `request=<业务广告位>`。

## AdMob 测试 ID

| 类型 | Android | iOS |
|---|---|---|
| App Open | `ca-app-pub-3940256099942544/9257395921` | `ca-app-pub-3940256099942544/5575463023` |
| Banner | `ca-app-pub-3940256099942544/6300978111` | `ca-app-pub-3940256099942544/2934735716` |
| Interstitial | `ca-app-pub-3940256099942544/1033173712` | `ca-app-pub-3940256099942544/4411468910` |
| Rewarded | `ca-app-pub-3940256099942544/5224354917` | `ca-app-pub-3940256099942544/1712485313` |
| Rewarded Interstitial | `ca-app-pub-3940256099942544/5354046379` | `ca-app-pub-3940256099942544/6978759866` |
| Native | `ca-app-pub-3940256099942544/2247696110` | `ca-app-pub-3940256099942544/3986624511` |
| Native Video | `ca-app-pub-3940256099942544/1044960115` | `ca-app-pub-3940256099942544/2521693316` |

测试广告也可能返回 `LoadAdError(code: 1, message: No ad to show)`。`double_native` 中任意一个请求无填充时，本轮双 Native 整体失败，这是预期行为。

插页式激励广告参考：[AdMob rewarded interstitial](https://developers.google.com/admob/flutter/rewarded-interstitial)。

## 关闭 Native Ad Validator

Google Mobile Ads 没有提供 Dart 运行时 API 关闭 Native Ad Validator，需要在宿主工程静态配置并重新构建。

iOS `Info.plist`：

```xml
<key>GADNativeAdValidatorEnabled</key>
<false/>
```

Android `AndroidManifest.xml` 的 `<application>`：

```xml
<meta-data
    android:name="com.google.android.gms.ads.flag.NATIVE_AD_DEBUGGER_ENABLED"
    android:value="false" />
```

关闭检查器前应确认自定义布局满足 AdMob Native 广告政策。

## Example 与验证

```bash
cd example
flutter pub get
flutter run
```

首页可进入 AdMob、Pangle、TopOn 的公开广告位测试、CloudX 公开插屏测试、AdMob + Pangle 混合业务测试及五个平台的 Debug UI。

TopOn 和 CloudX 默认使用双端官方测试配置。Demo 使用 CloudX 测试配置绑定的应用标识 `io.cloudx.sample`。配置来源见 [Demo 测试说明](example/README.md#topon-和-cloudx-官方测试示例)。
混合业务页覆盖启动开屏、单次和双轮全屏展示、独立 Native 缓存、双 Native 和 Banner。
MAX 调试工具需要配置 SDK Key。TopOn、CloudX 调试入口默认使用官方 Demo 配置。

验证命令：

```bash
for package in flutter_ad_core flutter_ad_admob flutter_ad_max flutter_ad_topon flutter_ad_pangle flutter_ad_cloudx; do
  (cd "packages/$package" && flutter pub get && flutter analyze lib test && flutter test) || exit 1
done

cd example
flutter pub get
flutter analyze
flutter build apk --debug
flutter build ios --debug --simulator --no-codesign
```

iOS example 仍使用 CocoaPods 为暂未支持 SPM 的平台插件解析原生依赖。
真机展示、收益回调和账号相关的 Debug UI 需要配置对应设备与凭据。

### 查询平台初始化状态

在加载成功回调中同步查询本次广告所属平台，或读取全部已注册平台的状态快照：

```dart
late final AdPlugin ads;
ads = AdPlugin(
  config: adConfigJson,
  platforms: [AdmobPlatform()],
  onEvent: (event) {
    if (event.eventType == AdEventType.loadSucceeded) {
      final status = ads.initializationStatus(event.source);
      final allStatuses = {
        for (final entry in ads.initializationStatuses.entries)
          entry.key.name: entry.value.toJson(),
      };
      // 将 status?.toJson() 或 allStatuses 加入业务上报参数。
    }
  },
);
await ads.init();
```

状态为 `notStarted`、`initializing`、`succeeded`、`failed`；失败记录包含
`error`。未注册的平台（或 null 来源）查询返回 null。快照不可修改，不随后续
初始化进度变化；dispose 后保留最后一次初始化结果供诊断，不代表当前可展示。

`succeeded` 表示平台初始化接口完成，并通过可获得的返回值检查：AdMob 的
initialize 完成不代表每个聚合 adapter 都 ready；MAX 必须返回配置；TopOn iOS
必须返回 succeed，Android 桥接层仅确认初始化调用完成。该状态不保证广告填充。
初始化维持顺序执行和失败即抛出的行为，失败后未执行的平台仍为 notStarted；
再次调用 init 可重试。配置读取失败不改变已经完成的 SDK 初始化结果。
