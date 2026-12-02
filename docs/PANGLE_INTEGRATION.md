# Pangle 聚合 SDK 接入指南 (`flutter_ad_pangle`)

> **文档复核日期**：`2026-11-30`（依赖基线锁定期：`2026-11-27` ~ `2026-11-30`）
>
> **官方文档依据**：
> - iOS：[【CN】【iOS】Pangle Mediation Integration Doc](https://bytedance.sg.larkoffice.com/docx/M9tIdWMUFowqmAxU7vjcUn3nnyb)
> - Android：[【CN】【Android】Pangle Mediation Integration Doc](https://bytedance.sg.larkoffice.com/docx/GpzOdcwW4oU9qFx3cX3cikM7nbb)

---

## 1. 薄基座支持范围

| 平台 | 核心 SDK | 可选原生调试工具 |
|---|---|---|
| iOS | `Ads-Global-M 8.5.6.2` | `Ads-Global-M/MTestSuite` |
| Android | `com.pangle.global:pag-sdk-m:8.5.6.0` | `com.pangle.global:test-suite:0.2.22` |

插件支持开屏、插屏和激励视频。example 的 AdMob + Pangle 混合瀑布流由 Flutter Core
分别调用两个平台的公开测试广告位。Pangle 聚合内部的第三方广告源由宿主按需配置，
其适配器及版本兼容性由宿主负责。

## 2. 原生接入

### iOS

正常安装 Flutter Pods 即会解析 Pangle Core。标准 example 使用 CocoaPods CDN。
如宿主选择添加其他聚合的 Pangle 广告源，应核对原生 SDK 版本与 framework 提供者。
`Ads-Global` 和 `Ads-Global-M` 均包含 `PAGAdSDK`，同时引入会产生冲突。

调试时可执行 `ENABLE_PANGLE_TEST_SUITE=1 pod install`。如果 Flutter 构建会自动重跑
`pod install`，构建命令也需要带该变量。发布前使用
`ENABLE_PANGLE_TEST_SUITE=0 pod install` 后做干净构建。

### Android

插件声明 Pangle Maven 仓库和 Core 依赖，并在 Debug 构建自动引入测试套件。
当前插件使用 `compileSdk 36` 与 Java／Kotlin 17，example 的 `minSdk` 为 24。

如宿主另行引入单网版 `com.pangle.global:pag-sdk`，可在对应宿主依赖上精确排除该模块。
保留聚合 Core 所需的 `pag-sdk-ad`、`pag-gecko` 和 `pag-apm`。

## 3. 原生调试入口

SDK 初始化后可调用 `PanglePlatform.showDebugger()`。公开测试广告位可通过正常加载和
展示 API 测试。原生调试套件单独启用，用于检查 SDK 状态和宿主选配的广告源。

## 4. Flutter 初始化、隐私配置与价值/收入口径

### 4.1 依赖与初始化示例

```yaml
dependencies:
  flutter_ad_pangle:
    git:
      url: https://github.com/yanmingLiu/flutter_ad_plugin.git
      path: packages/flutter_ad_pangle
      ref: v0.3.0
```

```dart
import 'package:flutter_ad_pangle/flutter_ad_pangle.dart';

final panglePlatform = PanglePlatform(
  appId: 'YOUR_PANGLE_APP_ID',
  logEnabled: true,
  // 隐私配置全字段可空，仅传入宿主明确获得的合规状态，插件绝不硬编码同意值
  privacy: const PanglePrivacyConfig(
    childDirected: null,
    gdprConsent: null,
    doNotSell: null,
    paConsent: null,
  ),
);

final adPlugin = AdPlugin(
  config: {
    'load_timeout': 7,
    'rewarded_load_timeout': 20,
    'open': [
      {'source': 'pangle', 'weight': 1, 'type': 'open', 'ad_id': 'OPEN_SLOT_ID'},
    ],
    'behavior': [
      {'source': 'pangle', 'weight': 1, 'type': 'interstitial', 'ad_id': 'INTERSTITIAL_SLOT_ID'},
    ],
    'level_h': [
      {'source': 'pangle', 'weight': 1, 'type': 'rewarded', 'ad_id': 'REWARDED_SLOT_ID'},
    ],
  },
  platforms: [panglePlatform],
  onEvent: (event) {
    // loadSucceeded 时可读取 event.estimatedRevenue 与 event.network
    // income 时可读取 event.revenue、event.currency 与 event.network
  },
);

await adPlugin.init();
```

### 4.2 价值与收入统一口径

1. **仅在 Dart 层换算一次**：原生端（Swift / Kotlin）只透传 SDK 返回的原始 `revenue`、`currency`、`network`，由 Dart 侧 `parsePangleRevenueMicros` 统一执行 `raw * 1_000_000`（例如 `0.003 -> 3000.0`）。
2. **严格校验无效值**：保留合法的 `0.0`；对 `null`、空字符串、负数、`NaN`、`Infinity` 返回 `null`，不伪造为 `0`。实际收入金额无效或 `currency` 为空时不触发 `AdEventType.income`。
3. **预测价值与实际收入分离**：
   - **加载预测价值 (`estimated_revenue`)**：加载成功时仅读取 `winEcpm`（不以 `showEcpm` 回填加载价），通过 `AdLoadResult.estimatedRevenue` 写入 `AdEventType.loadSucceeded` 事件的 `estimatedRevenue`。
   - **展示实际收入 (`income`)**：仅由展示后 SDK 的 `adDidReturnRevenue`（iOS） / `onAdReturnRevenue`（Android）回调驱动 `AdPaidCallback`，写入 `AdEventType.income` 的 `revenue` 字段；每个事件优先使用该 SDK 回调中解析出的 `network`，事件回调缺失时回退到该 `adHandle` 最近一次已知网络。
4. **生命周期与 30 秒迟到归因窗口**：
   - 仅当 SDK 明确触发 `userDidEarnReward` / `onUserEarnedReward` 时派发 `AdRewardedCallback`（关闭或播完不代替发奖）。
   - 对重复 `showed`、`dismissed`、`paid`、`rewarded`、`showFailed` 做幂等去重；加载超时或取消后若原生晚到，立即释放广告不入缓存池。
   - `dismissed` 或 `showFailed` 立即结束 `show()` Future 释放全屏锁；`dismissed` 后原生与 Dart 同时保留同一 `adHandle` 上下文 **30 秒**（可通过 `PanglePlatform(lateRevenueRetention: ...)` 调整）以归因迟到的收益回调，超时或调用 `dispose` 时立即销毁。

---

## 5. 真机联调与网络环境注意事项

- **非美国 IP 与真机要求**：Pangle 全球聚合（`Ads-Global-M` / `pag-sdk-m`）在**美国 IP** 或**iOS 模拟器**下部分三方广告源可能拒绝填充或缺少真实收益回调。联调与验收请在**非美国 IP**（如日本、韩国、新加坡、东南亚等）的**真机**环境下执行。
- **调试工具**：可通过 `await panglePlatform.showDebugger()` 唤起 Pangle Mediation 测试套件（仅 Debug 构建生效；未链接 `MTestSuite` / `test-suite` 时安全返回 `PangleDebuggerResult(supported: false)`）。
