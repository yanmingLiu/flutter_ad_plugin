import 'ad_identifiers.dart';

/// 缓存在广告实例旁的归因信息。
///
/// 记录该广告当前绑定的广告位与业务场景上下文，确保后续曝光、点击与收益
/// 回调都能准确归因到对应的业务来源。
class AdAttribution {
  /// 归属广告位。
  PlacementType placement;

  /// 业务传入的场景名。
  String eventName;

  /// 业务自定义透传参数。
  Map<String, dynamic>? extras;

  /// 创建归因上下文。
  AdAttribution({
    required this.placement,
    required this.eventName,
    this.extras,
  });
}

/// 缓存槽位状态基类。
sealed class AdSlotState {
  /// 所属广告位。
  final PlacementType placement;

  const AdSlotState({required this.placement});
}

/// 已成功加载并缓存的广告槽位。
class AdSlotLoaded extends AdSlotState {
  /// 底层广告对象或平台句柄。
  final Object ad;

  /// 所属聚合平台。
  final AdSource source;

  /// 广告形式。
  final AdType type;

  /// 广告单元 ID。
  final String adUnitId;

  /// 缓存去重键。
  final String cacheKey;

  /// 加载完成时间戳。
  final DateTime loadedAt;

  /// 关联归因上下文。
  final AdAttribution? attribution;

  /// 创建已加载槽位。
  AdSlotLoaded({
    required super.placement,
    required this.ad,
    required this.source,
    required this.type,
    required this.adUnitId,
    required this.cacheKey,
    required this.loadedAt,
    this.attribution,
  });
}

/// 失败的加载记录，用于保留最近一次错误原因。
class AdSlotFailed extends AdSlotState {
  /// 对应的缓存去重键。
  final String? cacheKey;

  /// 失败原因或异常对象。
  final Object? error;

  /// 创建失败状态记录。
  AdSlotFailed({required super.placement, this.cacheKey, this.error});
}

/// 适配器加载/预准备返回结果。
class AdLoadResult<TAd extends Object> {
  /// 加载成功时得到的广告对象或句柄；失败时为 `null`。
  final TAd? ad;

  /// 广告形式。
  final AdType type;

  /// 广告单元 ID。
  final String adUnitId;

  /// 失败时的异常或错误描述。
  final Object? error;

  /// 加载完成时 SDK 上报的实际填充三方广告网络。
  final String? network;

  /// 加载完成时 SDK 上报的预估收益（micros），若无可为 `null`。
  final double? estimatedRevenue;

  /// 构建成功的加载结果。
  const AdLoadResult.success({
    required this.ad,
    required this.type,
    required this.adUnitId,
    this.network,
    this.estimatedRevenue,
  }) : error = null;

  /// 构建失败的加载结果。
  const AdLoadResult.failure({
    required this.type,
    required this.adUnitId,
    required this.error,
  }) : ad = null,
       network = null,
       estimatedRevenue = null;

  /// 是否加载成功。
  bool get isSuccess => ad != null;
}

/// 单次全屏广告展示结果。
class AdShowResult {
  /// 是否成功展示。
  final bool shown;

  /// 业务请求展示的广告位。
  final PlacementType? requestedPlacement;

  /// 实际命中缓存的广告位。
  final PlacementType? shownPlacement;

  /// 实际展示的聚合平台。
  final AdSource? source;

  /// 实际展示的广告形式。
  final AdType? type;

  /// 实际展示的单元 ID。
  final String? adUnitId;

  /// 展示失败原因标识。
  final String? errorReason;

  /// 展示失败异常对象。
  final Object? error;

  /// 创建展示结果。
  const AdShowResult({
    required this.shown,
    this.requestedPlacement,
    this.shownPlacement,
    this.source,
    this.type,
    this.adUnitId,
    this.errorReason,
    this.error,
  });

  /// 请求展示的广告位名称。
  String? get requestedPlacementName => requestedPlacement?.name;

  /// 实际展示的广告位名称。
  String? get shownPlacementName => shownPlacement?.name;

  /// 广告形式名称。
  String? get typeName => type?.name;

  /// 聚合平台名称。
  String? get sourceName => source?.name;

  /// 构建成功的展示结果。
  factory AdShowResult.success({
    PlacementType? requestedPlacement,
    PlacementType? shownPlacement,
    AdSource? source,
    AdType? type,
    String? adUnitId,
  }) => AdShowResult(
    shown: true,
    requestedPlacement: requestedPlacement,
    shownPlacement: shownPlacement,
    source: source,
    type: type,
    adUnitId: adUnitId,
  );

  /// 构建失败的展示结果。
  factory AdShowResult.failure({
    Object? error,
    PlacementType? requestedPlacement,
    PlacementType? shownPlacement,
    AdSource? source,
    AdType? type,
    String? adUnitId,
    String? errorReason,
  }) => AdShowResult(
    shown: false,
    requestedPlacement: requestedPlacement,
    shownPlacement: shownPlacement,
    source: source,
    type: type,
    adUnitId: adUnitId,
    errorReason: errorReason,
    error: error,
  );
}

/// 连续多广告序列展示结果，[results] 按顺序记录每次尝试。
class AdSequenceShowResult {
  /// 业务发起请求的目标广告位。
  final PlacementType requestedPlacement;

  /// 各轮展示结果列表。
  final List<AdShowResult> results;

  /// 序列级别失败原因（如有）。
  final String? errorReason;

  /// 创建序列展示结果。
  const AdSequenceShowResult({
    required this.requestedPlacement,
    this.results = const [],
    this.errorReason,
  });

  /// 至少有一次广告成功展示时返回 `true`。
  bool get shown => results.any((result) => result.shown);

  /// 成功展示的广告数量。
  int get shownCount => results.where((result) => result.shown).length;

  /// 请求展示的广告位名称。
  String get requestedPlacementName => requestedPlacement.name;
}
