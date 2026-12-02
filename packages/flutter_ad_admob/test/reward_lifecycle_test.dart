import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_ad_admob/flutter_ad_admob.dart';
import 'package:flutter_ad_core/platform.dart' show InlineAdAdapter;
import 'package:flutter_test/flutter_test.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';
// ignore: implementation_imports
import 'package:google_mobile_ads/src/ad_instance_manager.dart'
    show instanceManager;

class _RewardedAd extends Fake implements RewardedAd {
  @override
  OnPaidEventCallback? onPaidEvent;

  @override
  FullScreenContentCallback<RewardedAd>? fullScreenContentCallback;

  @override
  ResponseInfo? get responseInfo => null;

  late OnUserEarnedRewardCallback reward;
  bool disposed = false;

  @override
  Future<void> show({
    required OnUserEarnedRewardCallback onUserEarnedReward,
  }) async {
    reward = onUserEarnedReward;
  }

  @override
  Future<void> dispose() async => disposed = true;
}

void main() {
  test('AdMob inline timeout still delivers a late ad to the cache', () async {
    final binding = TestWidgetsFlutterBinding.ensureInitialized();
    final messenger = binding.defaultBinaryMessenger;
    final channel = instanceManager.channel;
    int? adId;
    messenger.setMockMethodCallHandler(channel, (call) async {
      if (call.method == 'loadBannerAd' || call.method == 'loadNativeAd') {
        adId = call.arguments['adId'] as int;
      }
      return null;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));

    for (final adapter in <InlineAdAdapter>[
      AdmobBannerAdapter(),
      AdmobNativeAdapter(),
    ]) {
      adId = null;
      final lateAds = <Object>[];
      final result = await adapter.prepare(
        placement: const PlacementType('inline'),
        unit: AdUnitConfig(
          source: AdSource.admob,
          weight: 1,
          type: adapter.type,
          id: 'test-unit',
        ),
        timeout: Duration.zero,
        eventName: 'test',
        onLateAdLoaded: (ad, _, _) => lateAds.add(ad),
      );
      expect(result.error, isA<TimeoutException>());
      expect(adId, isNotNull);

      await messenger.handlePlatformMessage(
        channel.name,
        channel.codec.encodeMethodCall(
          MethodCall('onAdEvent', {'adId': adId, 'eventName': 'onAdLoaded'}),
        ),
        (_) {},
      );
      expect(lateAds, hasLength(1));
      adapter.dispose(lateAds.single);
    }
  });

  test(
    'registers test IDs before initialization and keeps existing IDs',
    () async {
      final binding = TestWidgetsFlutterBinding.ensureInitialized();
      final messenger = binding.defaultBinaryMessenger;
      final channel = instanceManager.channel;
      final methods = <String>[];

      messenger.setMockMethodCallHandler(channel, (call) async {
        if (call.method == '_init') return null;
        methods.add(call.method);
        switch (call.method) {
          case 'MobileAds#getRequestConfiguration':
            return RequestConfiguration(testDeviceIds: ['existing']);
          case 'MobileAds#updateRequestConfiguration':
            expect(call.arguments['testDeviceIds'], ['existing', 'new-id']);
            return null;
          case 'MobileAds#initialize':
            return InitializationStatus({});
        }
        fail('Unexpected SDK call ${call.method}');
      });
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));

      await AdmobPlatform(
        testDeviceIds: [' new-id ', '', 'new-id', 'existing'],
      ).init();

      expect(methods, [
        'MobileAds#getRequestConfiguration',
        'MobileAds#updateRequestConfiguration',
        'MobileAds#initialize',
      ]);
    },
  );

  test(
    'reward still reaches the caller after the SDK show Future returns',
    () async {
      final ad = _RewardedAd();
      final callbacks = <AdRawCallback>[];
      final result = AdmobRewardedAdapter().show(
        placement: const PlacementType('reward'),
        eventName: 'reward',
        ad: ad,
        onCallback: callbacks.add,
      );

      await Future<void>.delayed(Duration.zero);
      ad.reward(ad, RewardItem(3, 'credits'));
      ad.fullScreenContentCallback!.onAdDismissedFullScreenContent!(ad);

      expect((await result).shown, isTrue);
      expect(ad.disposed, isTrue);
      final reward = callbacks.whereType<AdRewardedCallback>().single;
      expect(reward.ad, same(ad));
      expect(reward.amount, 3);
    },
  );
}
