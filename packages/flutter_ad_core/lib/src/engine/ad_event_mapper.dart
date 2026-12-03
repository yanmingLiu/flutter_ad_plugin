import '../models/ad_events.dart';
import '../models/ad_identifiers.dart';
import '../platform/ad_adapter.dart';

/// 将适配器上报的原始 [AdRawCallback] 映射为结构化埋点事件 [AdEvent]。
class AdEventMapper {
  /// 转换一条原始生命周期回调。
  AdEvent map(
    AdRawCallback callback, {
    PlacementType? placement,
    PlacementType? requestedPlacement,
    required String eventName,
    Map<String, dynamic>? extras,
    AdType? adType,
    AdSource? source,
    String? adUnitId,
  }) {
    final now = DateTime.now();

    AdEvent build({
      required AdEventType eventType,
      String? network,
      double? revenue,
      double? estimatedRevenue,
      String? currency,
      int? rewardAmount,
      String? rewardLabel,
      int? errorCode,
      String? errorReason,
    }) {
      return AdEvent(
        eventType: eventType,
        requestedPlacement: requestedPlacement,
        placement: placement,
        adType: adType,
        source: source,
        adUnitId: adUnitId,
        revenue: revenue,
        estimatedRevenue: estimatedRevenue,
        currency: currency,
        rewardAmount: rewardAmount,
        rewardLabel: rewardLabel,
        errorCode: errorCode,
        errorReason: errorReason,
        timestamp: now,
        eventName: eventName,
        extras: extras,
        network: network,
      );
    }

    return switch (callback) {
      AdImpressionCallback(:final network) => build(
        eventType: AdEventType.showSuccess,
        network: network,
      ),
      AdPaidCallback(
        :final valueMicros,
        :final currencyCode,
        :final network,
        :final estimatedRevenue,
      ) =>
        build(
          eventType: AdEventType.income,
          revenue: valueMicros,
          estimatedRevenue: estimatedRevenue,
          currency: currencyCode,
          network: network,
        ),
      AdClickedCallback(:final network) => build(
        eventType: AdEventType.clicked,
        network: network,
      ),
      AdClosedCallback(:final network) => build(
        eventType: AdEventType.close,
        network: network,
      ),
      AdRewardedCallback(:final amount, :final label, :final network) => build(
        eventType: AdEventType.reward,
        rewardAmount: amount,
        rewardLabel: label,
        network: network,
      ),
      AdShowedCallback(:final network) => build(
        eventType: AdEventType.showSuccess,
        network: network,
      ),
      AdShowFailedCallback(
        :final errorCode,
        :final errorMessage,
        :final network,
      ) =>
        build(
          eventType: AdEventType.showFail,
          errorCode: errorCode,
          errorReason: errorMessage,
          network: network,
        ),
    };
  }
}
