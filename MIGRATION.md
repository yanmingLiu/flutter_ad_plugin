# 🔄 迁移指南（升级至 v0.4.1）

`v0.4.x` 为**架构精简与公开 API 收口版本**（自 `v0.4.0` 起不保留旧版兼容入口，`v0.4.1` 进一步完成 Pangle 底座对齐、iOS `LocalPodspecs` 收敛与 SKAN 补齐）。已接入旧版本（`0.1.x`–`0.3.x`）的宿主工程请按本指南或直接让 AI Coding Agent 完成升级。

---

## 🤖 AI 一键升级 Prompt

将以下提示词发给 AI（Cursor / Antigravity / Claude Code / Codex）：

```text
请严格按照 flutter_ad_plugin 仓库的 MIGRATION.md（v0.4.1）和 AI_INTEGRATION_GUIDE.md 升级当前宿主工程：
1. 更新 pubspec.yaml：移除旧根包 flutter_ad_plugin（若存在），按实际使用的平台声明对应子包并将平台分包 git ref 设为 v0.4.1；默认直接从平台包主入口导入 Core 符号，若仍需显式声明 flutter_ad_core，须将其 git ref 设为 v0.4.1 对应的完整 commit SHA（不可填 tag 名）。
2. 统一导入：将 flutter_ad_core/{ad_plugin,engine,models,platform}.dart 或旧包导入替换为已引入的平台包主入口（或 package:flutter_ad_core/flutter_ad_core.dart）。
3. 清理私有符号：将直接调用 Core 内部引擎类与平台内部 Adapter/EventHub/Handle/View/Options 的代码收敛到 AdPlugin 与各平台 *Platform。
4. 检查 Android 混淆及配置中的旧包名 com.example.flutter_ad_{pangle,topon}，替换为 io.github.yanmingliu.flutter_ad_{pangle,topon}。
5. 如使用了 Pangle/TopOn 且未另设调试参数，检查日志/iOS 构建缓存，完成后执行 flutter pub get 与 flutter analyze 验证。
```

---

## 1. 依赖与版本统一（`pubspec.yaml`）

1. 移除旧单包依赖 `flutter_ad_plugin`（若仍在 `0.1.x`）。
2. 所有已选**平台分包**统一使用 `ref: v0.4.1`（它们均已自动依赖并重导出 `flutter_ad_core`，宿主**默认无需显式声明 `flutter_ad_core`**）：
   - `packages/flutter_ad_admob`
   - `packages/flutter_ad_max`
   - `packages/flutter_ad_topon`
   - `packages/flutter_ad_pangle`
   - `packages/flutter_ad_cloudx`
3. **显式声明 `flutter_ad_core` 规则（重要）**：若业务代码需直接 `import 'package:flutter_ad_core/flutter_ad_core.dart';` 而在宿主 `pubspec.yaml` 显式添加 `flutter_ad_core`，其 `git.ref` **必须填 `v0.4.1` 对应的完整 40 位 commit SHA**，不能写 `ref: v0.4.1`（否则与平台包相对路径 `../flutter_ad_core` 解析出的 commit SHA 冲突，导致 `flutter pub get` 失败）：
   ```shell
   git ls-remote --tags https://github.com/yanmingLiu/flutter_ad_plugin.git refs/tags/v0.4.1 'refs/tags/v0.4.1^{}' | tail -n 1 | awk '{print $1}'
   ```
4. 若 iOS 通过 CocoaPods 引入任意广告源适配器，保持 `flutter.config.enable-swift-package-manager: false`。

---

## 2. 公开 API 收口对照表（破坏性变更）

### 2.1 Core 包（`flutter_ad_core`）

| 旧写法（已移除） | 新写法（`v0.4.0`） |
| --- | --- |
| `import 'package:flutter_ad_core/ad_plugin.dart';`<br>`import 'package:flutter_ad_core/models.dart';`<br>`import 'package:flutter_ad_core/platform.dart';` | 统一改用 `import 'package:flutter_ad_core/flutter_ad_core.dart';`（或直接导入对应平台包主入口） |
| `import 'package:flutter_ad_core/engine.dart';` 及内部引擎类型：`AdCacheService`、`AdDisplayGuard`、`AdGuardBlockReason`、`AdGuardResult`、`AdEventMapper`、`AdLoaderService`、`AdPresenter` | 已收归 `lib/src/engine/` 私有实现，不再对外导出；业务侧统一通过 `AdPlugin`（`init` / `updateConfig` / `preload` / `preloadPlacements` / `show` / `showSequence` / `loadBanner` / `loadNative` / `bannerWidget` / `nativeWidget` / `dispose`）调用 |

> **Core 保留公开符号**：`AdPlugin`、配置/事件/标识/结果模型（`AdConfig`、`AdConfigParser`、`AdConfigRepository`、`AdUnitConfig`、`PlacementPolicy`、`AdEvent`、`AdEventReporter`、`AdEventType`、`AdNotReadyCallback`、`AdNotReadyEvent`、`AdInitializationState`、`AdInitializationStatus`、`AdSource`、`AdType`、`PlacementType`、`AdAttribution`、`AdLoadResult`、`AdSequenceShowResult`、`AdShowResult`、`AdSlotFailed`、`AdSlotLoaded`、`AdSlotState`）以及自定义平台扩展协议（`AdPlatform`、`AdAdapterRegistry`、`AdAdapter`、`FullscreenAdAdapter`、`FullscreenAdPresenter`、`InlineAdAdapter`、`AdRawCallback` 等回调类型、`AppLogger`/`log`、`CancellationToken`、`CommonLoaderMixin`、`FullscreenShowSession`）。

### 2.2 平台分包收口清单

所有平台包均仅保留**平台装配类 + 公开配置/错误模型 + 必须暴露给宿主 View Factory 的控件**，内部 `*Adapter`、`*EventHub`、`*Handle`、`*Registry`、`*Options`、`parse*RevenueMicros` 等全部收归 `lib/src/`：

| 分包主入口 | 额外公开符号（其余内部符号已移除导出） | 旧写法替代方案 |
| --- | --- | --- |
| `flutter_ad_admob/flutter_ad_admob.dart` | `AdmobPlatform`、`NativeAdView`、`AdmobConsent`、`AdmobConsentDebugGeography`、`AdmobConsentError`、`AdmobConsentResult` | 内部 `Admob*Adapter` 改由 `AdmobPlatform` 自动装配，业务走 `AdPlugin`；UMP 隐私流程可选用 `AdmobConsent` |
| `flutter_ad_max/flutter_ad_max.dart` | `MaxPlatform` | 内部 `Max*Adapter`、`MaxEventHub`、`Max*Handle`、`Max*Options`、`MaxBannerView`、`MaxNativeView`、`MaxRequestRegistry` 改走 `AdPlugin` + `MaxPlatform`（`bannerWidget` / `nativeWidget` / `recoverDismissedShow`） |
| `flutter_ad_topon/flutter_ad_topon.dart` | `TopOnPlatform`、`TopOnAdError` | 内部 `TopOn*Adapter`、`TopOnEventHub`、`TopOn*Handle`、`TopOn*Options`、`TopOnBannerView`、`TopOnNativeView`、`topOnPaidCallback`、`topOnExtraMap` 改走 `AdPlugin` + `TopOnPlatform` |
| `flutter_ad_pangle/flutter_ad_pangle.dart` | `PanglePlatform`、`PanglePrivacyConfig`、`PangleAdError`、`PangleInitializationInfo`、`PangleDebuggerResult` | 内部 `PangleFullscreenAdapter`、`PangleEventHub`、`PangleAdHandle`、`parsePangleRevenueMicros`、`pangle*ChannelName` 改走 `AdPlugin` + `PanglePlatform` |
| `flutter_ad_cloudx/flutter_ad_cloudx.dart` | `CloudXPlatform`、`CloudXPrivacyConfig`、`CloudXAdError` | 内部 `CloudXAdHandle`、`CloudXGateway`、`parseCloudXRevenueMicros` 改走 `AdPlugin` + `CloudXPlatform` |

---

## 3. 原生工程与行为变更速查

1. **Android 包名与混淆规则**：`flutter_ad_pangle` 与 `flutter_ad_topon` 包名已从 `com.example.flutter_ad_*` 变更为 `io.github.yanmingliu.flutter_ad_pangle` 与 `io.github.yanmingliu.flutter_ad_topon`；若宿主 ProGuard / R8 规则引用了旧包名需同步替换。
2. **`flutter_ad_topon` 原生 Swift 增量升级缓存**：`0.4.0` 起 TopOn 原生插件改为 Android Kotlin + iOS Swift；若 iOS 增量构建报 `'FlutterAdTopOnPlugin' has different definitions in different modules`，删除 `build/ios/*/flutter_ad_topon`（或 `flutter clean`）并重跑 `pod install`。
3. **从 `0.2.x` 跨版本升级注意**：`PangleDependencyValidator` 已在 `0.3.0` 移除，请参照 [AI_INTEGRATION_GUIDE.md](AI_INTEGRATION_GUIDE.md) 在宿主层对齐适配器版本并配置冲突排除。

---

## 4. 升级自检命令

```bash
# 1. 检查宿主中是否残留已移除的旧入口或旧原生包名
rg -n "flutter_ad_core/(ad_plugin|engine|models|platform)\.dart|com\.example\.flutter_ad_|PangleDependencyValidator" lib/ android/ ios/

# 2. 同步依赖并静态检查
flutter pub get && flutter analyze
```
