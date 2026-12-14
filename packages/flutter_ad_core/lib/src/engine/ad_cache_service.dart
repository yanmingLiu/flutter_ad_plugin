import '../models/ad_identifiers.dart';
import '../models/ad_results.dart';

/// 广告缓存服务，按 `(placement, cacheId)` 作用域管理已加载广告槽位及归因上下文。
class AdCacheService {
  final Map<_AdCacheScope, List<AdSlotLoaded>> _loadedSlots = {};
  final Map<_AdCacheScope, Object> _lastErrors = {};
  final Map<Object, AdAttribution> _attributions = {};

  _AdCacheScope _scope(PlacementType placement, String? cacheId) =>
      _AdCacheScope(placement, cacheId);

  /// 指定作用域下是否至少存在一个可用槽位。
  bool hasSlot(PlacementType placement, {String? cacheId}) {
    final slots = _loadedSlots[_scope(placement, cacheId)];
    return slots != null && slots.isNotEmpty;
  }

  /// 返回指定作用域下的全部已加载槽位。
  List<AdSlotLoaded> getSlots(PlacementType placement, {String? cacheId}) {
    return _loadedSlots[_scope(placement, cacheId)] ?? const [];
  }

  /// 返回指定作用域下的可用槽位数量。
  int countFor(PlacementType placement, {String? cacheId}) =>
      getSlots(placement, cacheId: cacheId).length;

  /// 检查作用域下是否已缓存指定 `cacheKey` 的广告槽位。
  bool hasSlotWithKey(
    PlacementType placement,
    String cacheKey, {
    String? cacheId,
  }) {
    return getSlots(
      placement,
      cacheId: cacheId,
    ).any((slot) => slot.cacheKey == cacheKey);
  }

  /// 返回作用域下最近一次加载失败记录的错误对象（如有）。
  Object? lastErrorFor(PlacementType placement, {String? cacheId}) =>
      _lastErrors[_scope(placement, cacheId)];

  /// 标记作用域开始新一轮加载：保留现有可用槽位，并清理旧的错误标记。
  void beginLoading(PlacementType placement, {String? cacheId}) {
    _lastErrors.remove(_scope(placement, cacheId));
  }

  /// 提交本轮加载后的槽位集合，并按需记录最近一次失败原因。
  void commitSlots(
    PlacementType placement,
    List<AdSlotLoaded> slots, {
    Object? lastError,
    String? cacheId,
  }) {
    final scope = _scope(placement, cacheId);
    if (slots.isEmpty) {
      _loadedSlots.remove(scope);
    } else {
      _loadedSlots[scope] = List<AdSlotLoaded>.of(slots);
    }

    if (lastError == null) {
      _lastErrors.remove(scope);
    } else {
      _lastErrors[scope] = lastError;
    }
  }

  /// 向指定作用域追加一个已加载槽位。
  void addSlot(PlacementType placement, AdSlotLoaded slot, {String? cacheId}) {
    final existing = getSlots(placement, cacheId: cacheId);
    commitSlots(placement, [...existing, slot], cacheId: cacheId);
  }

  /// 从缓存中移除指定槽位并清理其归因上下文。
  void removeSlot(
    PlacementType placement,
    AdSlotLoaded slot, {
    String? cacheId,
  }) {
    final kept = getSlots(
      placement,
      cacheId: cacheId,
    ).where((s) => s.ad != slot.ad).toList();
    _attributions.remove(slot.ad);
    commitSlots(placement, kept, cacheId: cacheId);
  }

  /// 清空指定作用域下的所有槽位及错误记录。
  void clear(PlacementType placement, {String? cacheId}) {
    final scope = _scope(placement, cacheId);
    final slots = _loadedSlots.remove(scope);
    if (slots != null) {
      for (final slot in slots) {
        _attributions.remove(slot.ad);
      }
    }
    _lastErrors.remove(scope);
  }

  /// 获取作用域内的首个可用槽位。
  AdSlotLoaded? firstSlot(PlacementType placement, {String? cacheId}) =>
      getSlots(placement, cacheId: cacheId).firstOrNull;

  /// 获取作用域内首个不在 [exclude] 集合中的可用槽位。
  AdSlotLoaded? firstSlotExcluding(
    PlacementType placement,
    Set<AdSlotLoaded> exclude, {
    String? cacheId,
  }) {
    for (final slot in getSlots(placement, cacheId: cacheId)) {
      if (!exclude.contains(slot)) {
        return slot;
      }
    }
    return null;
  }

  /// 为广告实例设置或更新归因上下文。
  void setAttribution(
    Object ad,
    PlacementType placement, {
    required String eventName,
    Map<String, dynamic>? extras,
  }) {
    final existing = _attributions[ad];
    if (existing == null) {
      _attributions[ad] = AdAttribution(
        placement: placement,
        eventName: eventName,
        extras: extras,
      );
      return;
    }
    existing
      ..placement = placement
      ..eventName = eventName
      ..extras = extras;
  }

  /// 查询广告实例当前绑定的归因上下文。
  AdAttribution? getAttribution(Object ad) => _attributions[ad];

  /// 移除已销毁广告实例的归因上下文。
  void removeAttribution(Object ad) {
    _attributions.remove(ad);
  }

  /// 清空全部缓存状态与归因表。
  void disposeAll() {
    _loadedSlots.clear();
    _lastErrors.clear();
    _attributions.clear();
  }

  /// 保留指定全屏位的库存顺序和收入归因，返回需要释放的其他槽位。
  List<AdSlotLoaded> drainExcept(Set<PlacementType> retained) {
    if (retained.isEmpty) return drainAll();
    final removed = <AdSlotLoaded>[];
    final keptAds = <Object>{};
    _loadedSlots.removeWhere((scope, slots) {
      if (scope.cacheId == null && retained.contains(scope.placement)) {
        keptAds.addAll(slots.map((slot) => slot.ad));
        return false;
      }
      removed.addAll(slots);
      return true;
    });
    _lastErrors.clear();
    _attributions.removeWhere((ad, _) => !keptAds.contains(ad));
    return removed;
  }

  /// 排空并返还当前所有缓存槽位，便于上层逐一调用适配器释放 SDK 资源。
  List<AdSlotLoaded> drainAll() {
    final slots = _loadedSlots.values
        .expand((list) => list)
        .toList(growable: false);
    disposeAll();
    return slots;
  }
}

class _AdCacheScope {
  const _AdCacheScope(this.placement, this.cacheId);

  final PlacementType placement;
  final String? cacheId;

  @override
  bool operator ==(Object other) =>
      other is _AdCacheScope &&
      other.placement == placement &&
      other.cacheId == cacheId;

  @override
  int get hashCode => Object.hash(placement, cacheId);
}
