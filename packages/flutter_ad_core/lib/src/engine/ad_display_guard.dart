import 'package:flutter/widgets.dart';

import '../models/ad_config.dart';
import '../models/ad_identifiers.dart';

/// 广告展示被拦截的原因。
enum AdGuardBlockReason {
  /// 当前已有全屏广告正在展示（全屏互斥）。
  fullscreenShowing,

  /// 同一广告位的冷却时间（CD）尚未结束。
  samePlacementCooldown,

  /// 跨广告位的全局冷却时间（CD）尚未结束。
  differentPlacementCooldown,
}

/// 展示守卫检查结果。
class AdGuardResult {
  /// 允许本次展示。
  const AdGuardResult.allowed()
    : allowed = true,
      reason = null,
      retryAfterSeconds = null,
      relatedPlacement = null;

  /// 拦截本次展示，并附带原因与剩余冷却秒数（如适用）。
  const AdGuardResult.blocked({
    required this.reason,
    this.retryAfterSeconds,
    this.relatedPlacement,
  }) : allowed = false;

  /// 是否允许展示。
  final bool allowed;

  /// 被拦截的原因；允许展示时为 `null`。
  final AdGuardBlockReason? reason;

  /// 距离冷却结束的剩余秒数（仅冷却拦截时存在）。
  final int? retryAfterSeconds;

  /// 触发冷却的关联广告位。
  final PlacementType? relatedPlacement;
}

/// 广告展示策略守卫，负责全屏互斥锁与同位/全局冷却（CD）校验。
class AdDisplayGuard {
  /// 创建展示守卫；测试可注入自定义时钟 [now]。
  AdDisplayGuard({@visibleForTesting DateTime Function()? now})
    : _now = now ?? DateTime.now;

  final DateTime Function() _now;
  final Map<PlacementType, DateTime> _lastShownByPlacement = {};
  DateTime? _lastGlobalShownAt;
  PlacementType? _lastGlobalPlacement;
  Object? _session;

  /// 清空运行时守卫状态（供销毁与测试重置使用）。
  void resetForTesting() {
    _session = null;
    _lastShownByPlacement.clear();
    _lastGlobalShownAt = null;
    _lastGlobalPlacement = null;
  }

  /// 异步检查指定广告位当前是否允许展示。
  Future<AdGuardResult> canShow({
    required PlacementType placement,
    required AdConfigRepository configRepository,
  }) async {
    return _check(placement, await configRepository.getConfig());
  }

  /// 检查并尝试以互斥令牌 [session] 占位进入展示。
  AdGuardResult tryAcquire(
    PlacementType placement,
    AdConfig config,
    Object session,
  ) {
    final result = _check(placement, config);
    if (result.allowed) _session = session;
    return result;
  }

  /// 释放由 [session] 持有的全屏展示互斥锁。
  void release(Object session) {
    if (identical(_session, session)) _session = null;
  }

  AdGuardResult _check(PlacementType placement, AdConfig config) {
    if (_session != null) {
      return const AdGuardResult.blocked(
        reason: AdGuardBlockReason.fullscreenShowing,
      );
    }
    final policy = config.getPolicy(placement);
    if (!policy.isFullscreen) {
      return const AdGuardResult.allowed();
    }

    final now = _now();
    final last = _lastShownByPlacement[placement];
    if (last != null) {
      final elapsed = now.difference(last).inSeconds;
      // 系统时钟回拨时清理异常历史记录，避免广告位被永久锁死。
      if (elapsed < 0) {
        _lastShownByPlacement.remove(placement);
      } else if (elapsed < config.adCdSeconds) {
        return AdGuardResult.blocked(
          reason: AdGuardBlockReason.samePlacementCooldown,
          retryAfterSeconds: config.adCdSeconds - elapsed,
          relatedPlacement: placement,
        );
      }
    }

    final lastGlobalShownAt = _lastGlobalShownAt;
    final lastGlobalPlacement = _lastGlobalPlacement;
    if (lastGlobalShownAt != null && lastGlobalPlacement != null) {
      final elapsed = now.difference(lastGlobalShownAt).inSeconds;
      if (elapsed < 0) {
        _lastGlobalShownAt = null;
        _lastGlobalPlacement = null;
      } else if (lastGlobalPlacement != placement &&
          elapsed < config.adCdSeconds) {
        return AdGuardResult.blocked(
          reason: AdGuardBlockReason.differentPlacementCooldown,
          retryAfterSeconds: config.adCdSeconds - elapsed,
          relatedPlacement: lastGlobalPlacement,
        );
      }
    }

    return const AdGuardResult.allowed();
  }

  /// 在广告成功展示结算后记录本次展示时间，开启同位与全局冷却窗口。
  void markShowCompleted(PlacementType placement) {
    final now = _now();
    _lastShownByPlacement[placement] = now;
    _lastGlobalShownAt = now;
    _lastGlobalPlacement = placement;
  }
}
