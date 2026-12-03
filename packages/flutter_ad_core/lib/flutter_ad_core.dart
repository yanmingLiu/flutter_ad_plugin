/// 零广告 SDK 依赖的核心广告编排库。
///
/// 对外导出主门面 [AdPlugin]、配置与埋点模型、适配器扩展协议及公共生命周期会话工具；
/// 内部缓存与编排引擎实现收敛在 `lib/src/engine/` 目录中，不再作为公开 API 暴露。
library;

export 'src/ad_plugin.dart' show AdPlugin;
export 'src/engine/ad_display_guard.dart'
    show AdGuardBlockReason, AdGuardResult;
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
