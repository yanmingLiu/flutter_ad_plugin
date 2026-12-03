/// 零广告 SDK 依赖的核心广告编排库。
///
/// 对外导出主门面 [AdPlugin]、配置与埋点模型、适配器扩展协议及公共生命周期会话工具；
/// 为保证 `0.4.0` 对既有宿主的平滑兼容，内部引擎服务暂保留过渡导出（计划于 `0.5.0`
/// 从公开入口移除，宿主业务请统一通过 [AdPlugin] 调用）。
library;

export 'src/ad_plugin.dart' show AdPlugin;
// 0.4.0 过渡兼容导出（计划于 0.5.0 从公开入口移除）：
export 'src/engine/ad_cache_service.dart' show AdCacheService;
export 'src/engine/ad_display_guard.dart'
    show AdDisplayGuard, AdGuardBlockReason, AdGuardResult;
export 'src/engine/ad_event_mapper.dart' show AdEventMapper;
export 'src/engine/ad_loader_service.dart' show AdLoaderService;
export 'src/engine/ad_presenter.dart' show AdPresenter;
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
