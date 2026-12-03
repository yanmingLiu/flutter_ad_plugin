/// 零广告 SDK 依赖的核心广告编排库。
///
/// 对外仅导出主门面 [AdPlugin]、配置与埋点模型及平台适配器扩展协议；
/// 内部引擎服务收口在 `lib/src/engine/` 下，宿主业务统一通过 [AdPlugin] 调用。
library;

export 'src/ad_plugin.dart' show AdPlugin;
export 'src/models/ad_config.dart'
    show
        AdConfig,
        AdConfigParser,
        AdConfigRepository,
        AdUnitConfig,
        PlacementPolicy;
export 'src/models/ad_events.dart'
    show
        AdEvent,
        AdEventReporter,
        AdEventType,
        AdNotReadyCallback,
        AdNotReadyEvent;
export 'src/models/ad_identifiers.dart'
    show
        AdInitializationState,
        AdInitializationStatus,
        AdSource,
        AdType,
        PlacementType;
export 'src/models/ad_results.dart'
    show
        AdAttribution,
        AdLoadResult,
        AdSequenceShowResult,
        AdShowResult,
        AdSlotFailed,
        AdSlotLoaded,
        AdSlotState;
export 'src/platform/ad_adapter.dart'
    show
        AdAdapter,
        AdClickedCallback,
        AdClosedCallback,
        AdImpressionCallback,
        AdPaidCallback,
        AdRawCallback,
        AdRewardedCallback,
        AdShowFailedCallback,
        AdShowedCallback,
        FullscreenAdAdapter,
        FullscreenAdPresenter,
        InlineAdAdapter;
export 'src/platform/ad_platform.dart' show AdAdapterRegistry, AdPlatform;
export 'src/platform/app_logger.dart' show AppLogger, log;
export 'src/platform/cancellation_token.dart' show CancellationToken;
export 'src/platform/common_loader_mixin.dart' show CommonLoaderMixin;
export 'src/platform/fullscreen_show_session.dart' show FullscreenShowSession;
