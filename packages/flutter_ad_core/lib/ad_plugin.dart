@Deprecated('请改用 package:flutter_ad_core/flutter_ad_core.dart，此兼容入口将于 0.5.0 移除。')
library;

export 'src/ad_plugin.dart' show AdPlugin;
export 'src/models/ad_events.dart'
    show AdEvent, AdEventType, AdNotReadyEvent;
export 'src/models/ad_identifiers.dart'
    show AdInitializationState, AdInitializationStatus, AdSource;
export 'src/models/ad_results.dart'
    show AdSequenceShowResult, AdShowResult;
