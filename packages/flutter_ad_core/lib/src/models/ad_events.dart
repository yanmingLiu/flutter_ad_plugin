import 'ad_identifiers.dart';

/// 广告埋点事件类型，覆盖加载、展示、点击、收益、关闭与发奖全生命周期。
enum AdEventType {
  loadRequested,
  loadSucceeded,
  loadFailed,
  show,
  showSuccess,
  showFail,
  clicked,
  income,
  close,
  reward,
}

/// 广告生命周期埋点事件。
///
/// 由核心引擎在广告加载及展示的关键节点创建并回调给宿主；`eventName` 与
/// `extras` 字段不做解析，按宿主传入内容原样透传。
class AdEvent {
  /// 事件类型。
  final AdEventType? eventType;

  /// 发起展示请求的业务广告位（加载事件与非共享池展示时可为空）。
  final PlacementType? requestedPlacement;

  /// 实际加载或命中缓存的广告位。
  final PlacementType? placement;

  /// 广告形式。
  final AdType? adType;

  /// 聚合平台来源。
  final AdSource? source;

  /// 平台侧广告单元 ID。
  final String? adUnitId;

  /// 实际展示收益（单位 micros）。
  final double? revenue;

  /// 加载成功时 SDK 上报的预估收益（单位 micros）。
  final double? estimatedRevenue;

  /// 货币代码（如 `USD`）。
  final String? currency;

  /// 激励视频奖励数量。
  final int? rewardAmount;

  /// 激励视频奖励标签。
  final String? rewardLabel;

  /// 错误码。
  final int? errorCode;

  /// 错误原因描述。
  final String? errorReason;

  /// 事件生成时间戳。
  final DateTime? timestamp;

  /// 宿主传入的业务场景标识（如 `open_cold`、`reward_unlock`），原样透传。
  final String? eventName;

  /// 宿主传入的自定义透传参数，原样透传。
  final Map<String, dynamic>? extras;

  /// 实际填充的三方广告网络名称。
  final String? network;

  /// 创建埋点事件。
  AdEvent({
    this.eventType,
    this.requestedPlacement,
    this.placement,
    this.adType,
    this.source,
    this.adUnitId,
    this.revenue,
    this.estimatedRevenue,
    this.currency,
    this.rewardAmount,
    this.rewardLabel,
    this.errorCode,
    this.errorReason,
    this.timestamp,
    this.eventName,
    this.extras,
    this.network,
  });

  /// 请求广告位名称。
  String? get requestedPlacementName => requestedPlacement?.name;

  /// 实际广告位名称。
  String? get placementName => placement?.name;

  /// 广告形式名称。
  String? get adTypeName => adType?.name;

  /// 聚合平台名称。
  String? get sourceName => source?.name;

  /// 导出用于日志打印或上报的 JSON 映射。
  Map<String, Object?> toJson() {
    return {
      'event_type': eventType?.name,
      'requested_placement': requestedPlacement?.name,
      'placement': placement?.name,
      'ad_type': adType?.name,
      'ad_source': source?.name,
      'ad_unit_id': adUnitId,
      'revenue': revenue,
      'estimated_revenue': estimatedRevenue,
      'currency': currency,
      'reward_amount': rewardAmount,
      'reward_label': rewardLabel,
      'error_code': errorCode,
      'error_reason': errorReason,
      'timestamp': timestamp?.toIso8601String(),
      'event_name': eventName,
      'extras': extras,
      'network': network,
    };
  }
}

/// 埋点上报接口。
abstract class AdEventReporter {
  /// 上报一条生命周期事件。
  Future<void> report(AdEvent event);
}

/// 广告暂无可用缓存时回调给宿主的上下文事件。
///
/// 核心层仅提供上下文与建议提示文案，是否弹出提示由宿主自行决定。
class AdNotReadyEvent {
  /// 创建未就绪提示事件。
  const AdNotReadyEvent({
    required this.requestedPlacement,
    required this.showPlacement,
    required this.eventName,
    required this.message,
  });

  /// 业务请求展示的广告位名称。
  final String requestedPlacement;

  /// 实际检索缓存池时使用的守卫广告位名称。
  final String showPlacement;

  /// 业务传入的场景标识。
  final String eventName;

  /// 建议的提示文案。
  final String message;
}

/// 广告未就绪回调签名。
typedef AdNotReadyCallback = void Function(AdNotReadyEvent event);
