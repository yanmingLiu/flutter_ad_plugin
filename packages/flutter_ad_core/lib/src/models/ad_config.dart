import 'ad_identifiers.dart';

/// 广告配置的运行时模型，由 [AdConfigParser] 从 JSON 解析生成。
///
/// 所有广告行为（加载超时、展示冷却 CD、缓存池大小、策略等）均由本配置驱动。
class AdConfig {
  /// 通用广告加载超时（秒）。
  final int loadTimeoutSeconds;

  /// 激励类型广告加载超时（秒）。
  final int rewardedLoadTimeoutSeconds;

  /// 广告展示冷却时间（秒）。
  final int adCdSeconds;

  /// 公共全屏广告位列表（如 `behavior`、`behavior2`）。
  final List<PlacementType> commonPlacements;

  /// 高价值全屏广告位（优先从该广告位取缓存展示）。
  final PlacementType? highValuePlacement;

  /// 各广告位下的广告单元列表（已按权重降序排列）。
  final Map<PlacementType, List<AdUnitConfig>> placements;

  /// 显式配置的广告位展示策略。
  final Map<PlacementType, PlacementPolicy> policies;

  /// 创建运行时广告配置。
  const AdConfig({
    required this.loadTimeoutSeconds,
    this.rewardedLoadTimeoutSeconds = 7,
    required this.adCdSeconds,
    this.commonPlacements = const [],
    this.highValuePlacement,
    required this.placements,
    this.policies = const {},
  });

  /// 获取指定广告位配置的所有广告单元。
  List<AdUnitConfig> getUnits(PlacementType placement) =>
      placements[placement] ?? const [];

  /// 计算指定广告位的目标缓存数量。
  int cacheSizeFor(PlacementType placement, {int minimum = 1}) {
    var size = minimum;
    for (final unit in getUnits(placement)) {
      if (unit.poolSize > size) {
        size = unit.poolSize;
      }
    }
    return size;
  }

  /// 计算全屏广告位的目标缓存数量（包含全屏策略下的原生补位单元）。
  int fullscreenCacheSizeFor(PlacementType placement, {int minimum = 1}) {
    final policy = getPolicy(placement);
    return _cacheSizeFor(
      placement,
      minimum: minimum,
      include: (unit) =>
          unit.type.isFullscreen ||
          (policy.isFullscreen && unit.type == AdType.native),
    );
  }

  /// 计算原生广告位的目标缓存数量。
  int nativeCacheSizeFor(PlacementType placement, {int minimum = 1}) {
    return _cacheSizeFor(
      placement,
      minimum: minimum,
      include: (unit) => unit.type.isNative,
    );
  }

  int _cacheSizeFor(
    PlacementType placement, {
    required int minimum,
    required bool Function(AdUnitConfig unit) include,
  }) {
    var size = minimum;
    for (final unit in getUnits(placement).where(include)) {
      if (unit.poolSize > size) {
        size = unit.poolSize;
      }
    }
    return size;
  }

  /// 获取单个广告单元应使用的加载超时时长。
  Duration loadTimeoutFor(AdUnitConfig unit) {
    return Duration(
      seconds:
          unit.loadTimeoutSeconds ??
          (unit.type == AdType.rewarded ||
                  unit.type == AdType.rewardedInterstitial
              ? rewardedLoadTimeoutSeconds
              : loadTimeoutSeconds),
    );
  }

  /// 获取指定广告位的生效展示策略（未显式配置时回退至默认策略）。
  PlacementPolicy getPolicy(PlacementType placement) {
    return policies[placement] ??
        PlacementPolicy.defaultPolicy(this, placement);
  }

  /// 所有已配置的广告位。
  Iterable<PlacementType> get configuredPlacements => placements.keys;

  /// 判断指定广告位是否至少包含一个单元配置。
  bool hasPlacement(PlacementType placement) =>
      getUnits(placement).isNotEmpty;
}

/// 单个广告单元配置。
class AdUnitConfig {
  /// 所属聚合平台。
  final AdSource source;

  /// 瀑布流排序权重（数值越大优先级越高）。
  final int weight;

  /// 广告形式。
  final AdType type;

  /// 平台侧广告位 ID。
  final String id;

  /// 缓存去重键（同一单元多个 ID 时用于区分槽位）。
  final String cacheKey;

  /// 原生/横幅模板类型标识。
  final String? templateType;

  /// 原生工厂标识（如 AdMob NativeAdFactory）。
  final String? factoryId;

  /// 横幅展示模式。
  final String? bannerMode;

  /// 单单元覆盖的加载超时（秒）。
  final int? loadTimeoutSeconds;

  /// 缓存池目标容量。
  final int poolSize;

  /// 各平台私有的扩展参数（如 MAX 场景名、TopOn 布局/广告位参数），核心层仅透传不解析。
  final Map<String, Object?> options;

  /// 创建广告单元配置。
  const AdUnitConfig({
    required this.source,
    required this.weight,
    required this.type,
    required this.id,
    String? cacheKey,
    this.templateType,
    this.factoryId,
    this.bannerMode,
    this.loadTimeoutSeconds,
    this.poolSize = 1,
    this.options = const {},
  }) : cacheKey = cacheKey ?? id;

  /// 单元 ID 是否非空有效。
  bool get isValid => id.isNotEmpty;
}

/// 将 JSON 字典解析为运行时 [AdConfig]。
class AdConfigParser {
  /// 解析广告配置 JSON。
  AdConfig parse(Map<String, dynamic> json) {
    final placements = <PlacementType, List<AdUnitConfig>>{};

    json.forEach((key, value) {
      if (value is! List) return;

      final items = value
          .whereType<Map>()
          .map((item) => Map<String, dynamic>.from(item))
          .toList();
      if (items.isEmpty || !items.every(_looksLikeAdUnit)) {
        return;
      }

      final placement = PlacementType(key);
      final parsed = items.expand(_parseUnits).toList()
        ..sort((a, b) => b.weight.compareTo(a.weight));

      if (parsed.isNotEmpty) {
        placements[placement] = parsed;
      }
    });

    final commonList = _parsePlacementList(
      json['common_placements'] ?? json['common_placement'],
    );
    final highValueRaw = json['high_value_placement'];
    final highValuePlacement = highValueRaw is String && highValueRaw.isNotEmpty
        ? PlacementType(highValueRaw)
        : placements.containsKey(const PlacementType('level_h'))
        ? const PlacementType('level_h')
        : null;

    return AdConfig(
      loadTimeoutSeconds: (json['load_timeout'] as num?)?.toInt() ?? 7,
      rewardedLoadTimeoutSeconds:
          (json['rewarded_load_timeout'] as num?)?.toInt() ??
          (json['load_timeout'] as num?)?.toInt() ??
          7,
      adCdSeconds: (json['ad_cd'] as num?)?.toInt() ?? 30,
      commonPlacements: commonList.isEmpty
          ? const [PlacementType('behavior'), PlacementType('behavior2')]
          : commonList,
      highValuePlacement: highValuePlacement,
      placements: placements,
    );
  }

  bool _looksLikeAdUnit(Map<String, dynamic> json) {
    final hasSource = _stringValue(json['source'] ?? json['ad_source']) != null;
    final hasType = _stringValue(json['type'] ?? json['ad_type']) != null;
    final hasId = _parseAdUnitIds(json).isNotEmpty;
    return hasSource && hasType && hasId;
  }

  List<PlacementType> _parsePlacementList(Object? raw) {
    if (raw is String && raw.trim().isNotEmpty) {
      return [PlacementType(raw.trim())];
    }
    if (raw is! List) return const [];
    return raw
        .whereType<String>()
        .map((item) => item.trim())
        .where((item) => item.isNotEmpty)
        .map(PlacementType.new)
        .toList();
  }

  Iterable<AdUnitConfig> _parseUnits(Map<String, dynamic> json) sync* {
    final ids = _parseAdUnitIds(json);
    final typeRaw = _stringValue(json['type'] ?? json['ad_type']);
    final sourceRaw = _stringValue(json['source'] ?? json['ad_source']);
    if (ids.isEmpty || typeRaw == null || sourceRaw == null) {
      return;
    }

    for (var index = 0; index < ids.length; index++) {
      final id = ids[index];
      yield AdUnitConfig(
        source: AdSource(sourceRaw),
        weight:
            (json['weight'] as num?)?.toInt() ??
            (json['ad_weight'] as num?)?.toInt() ??
            0,
        type: AdType(typeRaw),
        id: id,
        cacheKey: '${sourceRaw}_${typeRaw}_${index}_$id',
        templateType: json['template_type'] as String?,
        factoryId: _stringValue(json['factory_id']),
        bannerMode: _stringValue(json['banner_mode']),
        loadTimeoutSeconds: (json['load_timeout'] as num?)?.toInt(),
        poolSize: ids.length,
        options: _parseOptions(json),
      );
    }
  }

  Map<String, Object?> _parseOptions(Map<String, dynamic> json) {
    final raw = json['options'];
    if (raw is! Map) return const {};
    return <String, Object?>{
      for (final entry in raw.entries)
        if (entry.key is String) entry.key as String: entry.value,
    };
  }

  List<String> _parseAdUnitIds(Map<String, dynamic> json) {
    final ids = <String>[];

    void addId(Object? value) {
      if (value is! String) return;
      final id = value.trim();
      if (id.isNotEmpty) ids.add(id);
    }

    addId(json['id'] ?? json['ad_id']);
    addId(json['ad_id2']);

    final idsRaw = json['ids'];
    if (idsRaw is List) {
      for (final id in idsRaw) {
        addId(id);
      }
    }

    final numberedKeys =
        json.keys
            .whereType<String>()
            .where((key) => RegExp(r'^id\d+$').hasMatch(key))
            .toList()
          ..sort((a, b) {
            final aIndex = int.tryParse(a.substring(2)) ?? 0;
            final bIndex = int.tryParse(b.substring(2)) ?? 0;
            return aIndex.compareTo(bIndex);
          });

    for (final key in numberedKeys) {
      addId(json[key]);
    }

    return ids;
  }

  String? _stringValue(Object? value) {
    if (value is! String) return null;
    final text = value.trim();
    return text.isEmpty ? null : text;
  }
}

/// 广告配置仓储接口。
abstract class AdConfigRepository {
  /// 获取当前生效的广告配置。
  Future<AdConfig> getConfig();
}

/// 单个广告位的展示策略。
class PlacementPolicy {
  /// 是否走全屏展示与冷却路径。
  final bool isFullscreen;

  /// 无可用缓存时是否触发 `onAdNotReady` 提示回调。
  final bool showNotReadyToast;

  /// 自定义的未就绪提示文案。
  final String? notReadyMsg;

  /// 允许在该广告位展示的广告形式白名单。
  final Set<AdType>? allowedTypes;

  /// 创建展示策略。
  const PlacementPolicy({
    required this.isFullscreen,
    this.showNotReadyToast = false,
    this.notReadyMsg,
    this.allowedTypes,
  });

  /// 根据广告位及其单元配置推导默认展示策略。
  factory PlacementPolicy.defaultPolicy(
    AdConfig config,
    PlacementType placement,
  ) {
    final isSharedFullscreenPlacement =
        config.commonPlacements.contains(placement) ||
        config.highValuePlacement == placement;
    return PlacementPolicy(
      isFullscreen:
          isSharedFullscreenPlacement ||
          config.getUnits(placement).any((unit) => unit.type.isFullscreen),
    );
  }

  /// 判断指定广告形式是否被当前策略允许。
  bool supports(AdType type) {
    if (allowedTypes != null) {
      return allowedTypes!.contains(type);
    }
    return isFullscreen
        ? type.isFullscreen || type.isNative
        : type.isNative || type.isBanner;
  }
}
