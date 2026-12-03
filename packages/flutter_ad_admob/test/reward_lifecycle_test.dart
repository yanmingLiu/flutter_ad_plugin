import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_ad_admob/flutter_ad_admob.dart';
// ignore: implementation_imports
import 'package:flutter_ad_admob/src/admob_fullscreen_adapters.dart';
// ignore: implementation_imports
import 'package:flutter_ad_admob/src/admob_inline_adapters.dart';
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

class _InitializedAdmobPlatform extends AdmobPlatform {
  @override
  Future<void> init() async {}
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

  testWidgets(
    'fullscreen Native uses the full-screen factory and disposes after closing',
    (tester) async {
      final messenger = tester.binding.defaultBinaryMessenger;
      final channel = instanceManager.channel;
      final calls = <MethodCall>[];
      messenger.setMockMethodCallHandler(channel, (call) async {
        calls.add(call);
        return null;
      });
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));

      late BuildContext context;
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (value) {
              context = value;
              return const SizedBox();
            },
          ),
        ),
      );

      final events = <AdEvent>[];
      final plugin = AdPlugin(
        config: {
          'behavior2': [
            {'source': 'admob', 'type': 'native', 'ad_id': 'unit', 'weight': 1},
          ],
        },
        platforms: [_InitializedAdmobPlatform()],
        onEvent: events.add,
      );
      addTearDown(plugin.dispose);
      await plugin.init();
      final pending = plugin.preload('behavior2', eventName: 'test');
      await tester.pump();
      final load = calls.singleWhere((call) => call.method == 'loadNativeAd');
      expect(load.arguments['factoryId'], 'fullScreenNative');
      await messenger.handlePlatformMessage(
        channel.name,
        channel.codec.encodeMethodCall(
          MethodCall('onAdEvent', {
            'adId': load.arguments['adId'],
            'eventName': 'onAdLoaded',
          }),
        ),
        (_) {},
      );
      expect(await pending, isTrue);
      final showing = plugin.show(
        'behavior2',
        context: context,
        eventName: 'test',
      );
      await tester.pumpAndSettle();

      expect(find.byType(NativeAdView), findsOneWidget);
      expect(
        events.where((event) => event.eventType == AdEventType.close),
        isEmpty,
      );
      await tester.tap(find.byType(CloseButton));
      await tester.pumpAndSettle();

      expect((await showing).shown, isTrue);
      expect(
        events.where((event) => event.eventType == AdEventType.close),
        hasLength(1),
      );
      expect(find.byType(NativeAdView), findsNothing);
      expect(calls.where((call) => call.method == 'disposeAd'), hasLength(1));
      await plugin.dispose();
      await tester.pump();
    },
  );

  test(
    'registers test IDs before initialization and preserves existing config',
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
            return RequestConfiguration(
              maxAdContentRating: MaxAdContentRating.pg,
              // ignore: deprecated_member_use
              tagForChildDirectedTreatment: TagForChildDirectedTreatment.yes,
              // ignore: deprecated_member_use
              tagForUnderAgeOfConsent: TagForUnderAgeOfConsent.no,
              ageRestrictedTreatment: AgeRestrictedTreatment.teen,
              testDeviceIds: ['existing'],
            );
          case 'MobileAds#updateRequestConfiguration':
            expect(call.arguments['maxAdContentRating'], MaxAdContentRating.pg);
            expect(
              call.arguments['tagForChildDirectedTreatment'],
              // ignore: deprecated_member_use
              TagForChildDirectedTreatment.yes,
            );
            expect(
              call.arguments['tagForUnderAgeOfConsent'],
              // ignore: deprecated_member_use
              TagForUnderAgeOfConsent.no,
            );
            expect(
              call.arguments['ageRestrictedTreatment'],
              AgeRestrictedTreatment.teen.index,
            );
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
    'reward and paid events reach caller without hardcoded estimatedRevenue=0',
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
      ad.onPaidEvent!(ad, 2500.0, PrecisionType.estimated, 'USD');
      ad.reward(ad, RewardItem(3, 'credits'));
      ad.fullScreenContentCallback!.onAdDismissedFullScreenContent!(ad);

      expect((await result).shown, isTrue);
      expect(ad.disposed, isTrue);
      final paid = callbacks.whereType<AdPaidCallback>().single;
      expect(paid.valueMicros, 2500.0);
      expect(paid.currencyCode, 'USD');
      expect(paid.estimatedRevenue, isNull);
      final reward = callbacks.whereType<AdRewardedCallback>().single;
      expect(reward.ad, same(ad));
      expect(reward.amount, 3);
    },
  );
}
