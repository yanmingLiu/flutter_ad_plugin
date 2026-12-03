/// 广告位标识（对字符串做轻量封装，支持业务按需扩展）。
class PlacementType {
  /// 广告位名称。
  final String name;

  /// 使用广告位名称创建 [PlacementType]。
  const PlacementType(this.name);

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is PlacementType &&
          runtimeType == other.runtimeType &&
          name == other.name;

  @override
  int get hashCode => name.hashCode;

  @override
  String toString() => name;
}

/// 广告形式标识（对字符串做轻量封装，支持业务按需扩展）。
class AdType {
  /// 广告形式名称。
  final String name;

  /// 使用形式名称创建 [AdType]。
  const AdType(this.name);

  /// 开屏广告。
  static const open = AdType('open');

  /// 插屏广告。
  static const interstitial = AdType('interstitial');

  /// 激励视频广告。
  static const rewarded = AdType('rewarded');

  /// 激励插屏广告。
  static const rewardedInterstitial = AdType('rewarded_interstitial');

  /// 原生信息流广告。
  static const native = AdType('native');

  /// 双原生信息流广告（原子成对加载）。
  static const doubleNative = AdType('double_native');

  /// 横幅广告。
  static const banner = AdType('banner');

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is AdType && runtimeType == other.runtimeType && name == other.name;

  @override
  int get hashCode => name.hashCode;

  /// 是否属于全屏交互形式。
  bool get isFullscreen =>
      this == open ||
      this == interstitial ||
      this == rewarded ||
      this == rewardedInterstitial;

  /// 是否属于原生信息流形式（含双原生）。
  bool get isNative => this == native || this == doubleNative;

  /// 是否属于双原生信息流形式。
  bool get isDoubleNative => this == doubleNative;

  /// 是否属于横幅形式。
  bool get isBanner => this == banner;

  @override
  String toString() => name;
}

/// 单个已注册广告平台的初始化生命周期状态。
enum AdInitializationState { notStarted, initializing, succeeded, failed }

/// 广告平台初始化状态快照（仅反映初始化本身，不代表广告已填充）。
class AdInitializationStatus {
  /// 初始化状态。
  final AdInitializationState state;

  /// 初始化失败时的异常对象。
  final Object? error;

  /// 创建初始化状态快照。
  const AdInitializationStatus({required this.state, this.error});

  /// 是否已成功完成初始化。
  bool get isSuccess => state == AdInitializationState.succeeded;

  /// 转为便于日志/上报使用的键值映射。
  Map<String, Object?> toJson() => {
    'state': state.name,
    if (error != null) 'error': error.toString(),
  };
}

/// 广告聚合平台来源标识。
class AdSource {
  /// 平台名称。
  final String name;

  /// 使用平台名称创建 [AdSource]。
  const AdSource(this.name);

  /// Google Mobile Ads（AdMob）。
  static const admob = AdSource('admob');

  /// AppLovin MAX。
  static const max = AdSource('max');

  /// TopOn。
  static const topon = AdSource('topon');

  /// Pangle Mediation（穿山甲海外聚合）。
  static const pangle = AdSource('pangle');

  /// CloudX。
  static const cloudx = AdSource('cloudx');

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is AdSource &&
          runtimeType == other.runtimeType &&
          name == other.name;

  @override
  int get hashCode => name.hashCode;

  @override
  String toString() => name;
}
