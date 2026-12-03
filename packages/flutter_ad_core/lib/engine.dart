@Deprecated('请改用 package:flutter_ad_core/flutter_ad_core.dart，此兼容入口将于 0.5.0 移除。')
library;

export 'src/engine/ad_cache_service.dart' show AdCacheService;
export 'src/engine/ad_display_guard.dart'
    show AdDisplayGuard, AdGuardBlockReason, AdGuardResult;
export 'src/engine/ad_event_mapper.dart' show AdEventMapper;
export 'src/engine/ad_loader_service.dart' show AdLoaderService;
export 'src/engine/ad_presenter.dart' show AdPresenter;
