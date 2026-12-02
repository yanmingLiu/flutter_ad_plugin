# 广告插件测试 Demo

在 Android 或 iOS 上运行 example。首页可以进入混合业务测试、单平台测试或原生调试工具。平台插件负责引入 Core 和调试支持。公开测试广告不需要额外安装 Pangle 的第三方广告源适配器。

```bash
cd example
flutter run
```

## 广告加载和展示

| 入口 | 覆盖范围 |
| --- | --- |
| 混合业务测试 | AdMob 和 Pangle 混合瀑布流、冷启动和热启动开屏、业务插屏、激励优先展示、原生和 Banner |
| AdMob 广告测试 | 开屏、插屏、激励视频、激励插屏、原生、原生视频和 Banner |
| Pangle 广告测试 | 开屏、插屏和激励视频 |

AdMob 根据设备系统选择公开测试广告位。Pangle 默认使用
[官方公开 App ID 和竖屏瀑布流广告位](https://www.pangleglobal.com/integration/How-to-Test-Pangle-Ads-with-Ad-ID)。
若使用自己的 Pangle App，请同时设置 `PANGLE_APP_ID`、`PANGLE_OPEN_SLOT_ID`、
`PANGLE_INTERSTITIAL_SLOT_ID` 和 `PANGLE_REWARDED_SLOT_ID`。
业务页通过 `lib/integration_templates.dart` 中的 `localAdConfig` 配置广告源和权重。

## 平台调试工具

| 平台 | 工具 | 所需配置 |
| --- | --- | --- |
| AdMob | Ad Inspector | 使用 AdMob 测试设备，或通过 `ADMOB_TEST_DEVICE_IDS` 传入 Google Mobile Ads SDK 打印的测试设备 ID |
| AppLovin MAX | Mediation Debugger | `MAX_SDK_KEY`，可选 `MAX_TEST_DEVICE_ADVERTISING_IDS` |
| TopOn | Debugger UI | Debug 构建，`TOPON_APP_ID`、`TOPON_APP_KEY`、`TOPON_DEBUG_KEY` |
| Pangle | Mediation 测试套件 | 构建时启用测试套件，见下文 |
| CloudX | Mediation Debugger | `CLOUDX_APP_KEY`，对应当前应用标识 |

用 `flutter run --dart-define=KEY=VALUE` 传入表中的平台凭据。只需配置要打开的调试工具。AdMob 和 MAX 的可选测试设备标识用逗号分隔。TopOn 的 Core 和 Debug UI 由 `flutter_ad_topon` 提供。Android Debug 会自动带入调试工具。iOS 联调时在 example 的 `ios` 目录执行 `ENABLE_TOPON_DEBUG_UI=1 pod install`。构建若自动执行 `pod install`，也要传同一个环境变量。发版前关闭该变量，重跑 `pod install` 并使用干净的构建产物。iOS 测试需要设备 IDFA 时，可按系统提示授权。

### TopOn iOS

若在自己的 Flutter 应用里接入 TopOn，在现有 Podfile 的 `post_install` 里加入下列两行，保留 Flutter 原有的安装逻辑：

```ruby
require_relative '.symlinks/plugins/flutter_ad_topon/ios/secmtp_sdk_build_support'
flutter_ad_topon_configure_secmtp_sdk(installer)
```

官方 `secmtp_sdk 1.0.18` 的 podspec 缺少 `TPNiOS` 依赖声明。上述函数补齐该 Pod target 的构建顺序和 framework 搜索路径。TopOn 的 Core 和调试工具版本由插件声明。

### Pangle 测试套件

iOS 在 example 的 `ios` 目录执行 `ENABLE_PANGLE_TEST_SUITE=1 pod install`。如果 Flutter 构建会重新执行 `pod install`，构建命令也需要带上这个环境变量。Android 的 Pangle 插件在 Debug 构建中自动接入套件。公开广告位测试可以直接从首页进入 Pangle 广告测试页。

更多原生接入信息见 [Pangle 接入说明](../docs/PANGLE_INTEGRATION.md) 和 [CloudX 接入说明](../docs/CLOUDX_INTEGRATION.md)。
