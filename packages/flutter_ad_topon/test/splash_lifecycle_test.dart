import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_ad_topon/flutter_ad_topon.dart';
// ignore: implementation_imports
import 'package:flutter_ad_topon/src/ad_callbacks.dart';
// ignore: implementation_imports
import 'package:flutter_ad_topon/src/adapters.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:secmtp_sdk/at_index.dart';

void main() {
  final binding = TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'TopOn releases native resources only for the placement owner',
    () async {
      final hub = TopOnEventHub();
      addTearDown(hub.dispose);
      final messenger = binding.defaultBinaryMessenger;
      const channel = AnythinkSdk.channel;
      final calls = <MethodCall>[];
      messenger.setMockMethodCallHandler(channel, (call) async {
        calls.add(call);
        return call.method == 'removeNativeAd' ? true : '';
      });
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));

      TopOnBannerHandle banner() =>
          TopOnBannerHandle(placementId: 'shared', extraMap: {}, size: {});
      final owner = banner();
      final duplicate = banner();
      final native = TopOnNativeHandle(
        placementId: 'shared',
        extraMap: {},
        isAdaptiveHeight: false,
      );

      expect(hub.registerBanner(owner), isTrue);
      expect(hub.registerBanner(duplicate), isFalse);
      expect(hub.registerNative(native), isFalse);
      hub.releaseBanner(duplicate);
      expect(calls, isEmpty);

      hub.releaseBanner(owner);
      expect(calls.single.method, 'removeBannerAd');
      expect(hub.registerNative(native), isTrue);
      hub.releaseNative(native);
      expect(calls.last.method, 'removeNativeAd');
    },
  );

  for (final targetPlatform in [TargetPlatform.android, TargetPlatform.iOS]) {
    test(
      'TopOn $targetPlatform initializes using the SDK log switch before opening debugger',
      () async {
        debugDefaultTargetPlatformOverride = targetPlatform;
        addTearDown(() => debugDefaultTargetPlatformOverride = null);
        final platform = TopOnPlatform(
          appId: 'test-app',
          appKey: 'test-key',
          debugKey: ' debug-key ',
          logEnabled: true,
        );
        addTearDown(platform.dispose);
        final messenger = binding.defaultBinaryMessenger;
        const channel = MethodChannel('flutter_ad_topon/debugger');
        final calls = <MethodCall>[];
        messenger.setMockMethodCallHandler(channel, (call) async {
          expect(call.method, 'open');
          calls.add(call);
          return null;
        });
        addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
        messenger.setMockMethodCallHandler(AnythinkSdk.channel, (call) async {
          calls.add(call);
          if (call.method == 'setLogEnabled') {
            return targetPlatform == TargetPlatform.android
                ? Completer<bool>().future
                : true;
          }
          expect(call.method, 'initSDK');
          return targetPlatform == TargetPlatform.android ? '' : 'succeed';
        });
        addTearDown(
          () => messenger.setMockMethodCallHandler(AnythinkSdk.channel, null),
        );

        await platform.init().timeout(const Duration(seconds: 2));
        await platform.showDebugger();

        expect(calls.map((call) => call.method), [
          'setLogEnabled',
          'initSDK',
          'open',
        ]);
        expect(calls.first.arguments, {'logEnabled': true});
        expect(calls.last.arguments, 'debug-key');
      },
    );
  }

  test(
    'TopOn finishes splash on didClose and reports event networks',
    () async {
      final hub = TopOnEventHub()..install();
      addTearDown(hub.dispose);
      final messenger = binding.defaultBinaryMessenger;
      const channel = AnythinkSdk.channel;
      messenger.setMockMethodCallHandler(channel, (call) async {
        if (call.method == 'getSplashValidAds') {
          return '[{"network_name":"Pangle","publisher_revenue":0.01}]';
        }
        return 'success';
      });
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));

      Future<void> emit(String event, [String? network]) async {
        await messenger.handlePlatformMessage(
          channel.name,
          channel.codec.encodeMethodCall(
            MethodCall('SplashCall', {
              'callbackName': event,
              'placementID': 'splash',
              'extraDic': {'network_name': ?network},
            }),
          ),
          (_) {},
        );
        await Future<void>.delayed(Duration.zero);
      }

      final adapter = TopOnFullscreenAdapter(type: AdType.open, eventHub: hub);
      final load = adapter.load(
        placement: const PlacementType('open'),
        unit: const AdUnitConfig(
          source: AdSource.topon,
          weight: 1,
          type: AdType.open,
          id: 'splash',
        ),
        timeout: const Duration(seconds: 1),
        eventName: 'test',
      );
      await emit('splashDidFinishLoading');
      final loaded = await load;
      expect(loaded.network, 'Pangle');

      final callbacks = <AdRawCallback>[];
      var closed = 0;
      final result = adapter.show(
        placement: const PlacementType('open'),
        eventName: 'test',
        ad: loaded.ad!,
        onClosed: () => closed++,
        onCallback: callbacks.add,
      );

      await emit('splashDidShowSuccess', 'AdMob');
      await emit('splashWillClose', 'AdMob');
      expect(closed, 0);
      expect(callbacks.whereType<AdClosedCallback>(), isEmpty);
      await emit('splashDidClose');

      expect((await result).shown, isTrue);
      expect(closed, 1);
      expect(callbacks.whereType<AdShowedCallback>().single.network, 'AdMob');
      expect(callbacks.whereType<AdClosedCallback>().single.network, 'Pangle');
    },
  );

  test(
    'TopOn bounds metadata and display startup and drains late events',
    () async {
      final hub = TopOnEventHub()..install();
      addTearDown(hub.dispose);
      final messenger = binding.defaultBinaryMessenger;
      const channel = AnythinkSdk.channel;
      messenger.setMockMethodCallHandler(
        channel,
        (_) => Completer<Object?>().future,
      );
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));

      final adapter = TopOnFullscreenAdapter(
        type: AdType.interstitial,
        eventHub: hub,
        showTimeout: const Duration(milliseconds: 30),
      );
      const placement = PlacementType('inter');
      const unit = AdUnitConfig(
        source: AdSource.topon,
        type: AdType.interstitial,
        id: 'silent',
        weight: 1,
      );

      Future<void> emit(String event) async {
        await messenger.handlePlatformMessage(
          channel.name,
          channel.codec.encodeMethodCall(
            MethodCall('InterstitialCall', {
              'callbackName': event,
              'placementID': unit.id,
              'requestMessage': 'succeed',
            }),
          ),
          (_) {},
        );
        await Future<void>.delayed(Duration.zero);
      }

      Future<TopOnFullscreenHandle> load() async {
        final pending = adapter.load(
          placement: placement,
          unit: unit,
          timeout: const Duration(seconds: 2),
          eventName: 'load',
        );
        await emit('interstitialAdDidFinishLoading');
        final loaded = await pending;
        expect(loaded.isSuccess, isTrue);
        expect(loaded.estimatedRevenue, isNull);
        expect(loaded.network, isNull);
        return loaded.ad! as TopOnFullscreenHandle;
      }

      final first = await load();
      final timeout = await adapter
          .show(placement: placement, eventName: 'show', ad: first)
          .timeout(const Duration(seconds: 1));
      expect(timeout.errorReason, 'show_timeout');
      adapter.dispose(first);
      expect(first.disposed, isFalse);
      await emit('interstitialAdDidClose');
      expect(first.disposed, isTrue);

      final second = await load();
      final callbacks = <AdRawCallback>[];
      final showing = adapter.show(
        placement: placement,
        eventName: 'show',
        ad: second,
        onCallback: callbacks.add,
      );
      await emit('interstitialDidShowSucceed');
      expect(hub.recoverDismissedShow(unit.id), isTrue);
      expect((await showing).shown, isTrue);
      expect(second.disposed, isFalse);
      await emit('interstitialAdDidClose');
      expect(second.disposed, isTrue);
      expect(callbacks.whereType<AdClosedCallback>(), hasLength(1));
    },
  );

  test(
    'TopOn load/show/timeout complete when Android native wrapper never replies',
    () async {
      final hub = TopOnEventHub(
        lateLoadRetention: const Duration(milliseconds: 40),
      )..install();
      addTearDown(hub.dispose);
      final messenger = binding.defaultBinaryMessenger;
      const channel = AnythinkSdk.channel;
      messenger.setMockMethodCallHandler(channel, (call) {
        if (call.method == 'getInterstitialValidAds') {
          return Future<Object?>.value(
            '[{"network_name":"Mintegral","publisher_revenue":0.004}]',
          );
        }
        // Simulate secmtp_sdk 1.0.18 Android fire-and-forget methods that never
        // invoke result.success(...).
        return Completer<Object?>().future;
      });
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));

      Future<void> emit(String event, String placementId) async {
        await messenger.handlePlatformMessage(
          channel.name,
          channel.codec.encodeMethodCall(
            MethodCall('InterstitialCall', {
              'callbackName': event,
              'placementID': placementId,
              'requestMessage': 'succeed',
              'extraDic': const {'network_name': 'Mintegral'},
            }),
          ),
          (_) {},
        );
        await Future<void>.delayed(Duration.zero);
      }

      final adapter = TopOnFullscreenAdapter(
        type: AdType.interstitial,
        eventHub: hub,
      );
      const unit = AdUnitConfig(
        source: AdSource.topon,
        weight: 1,
        type: AdType.interstitial,
        id: 'android-no-reply',
      );

      // 1. Load & show succeed even though loadInterstitialAd/showInterstitialAd never reply.
      final loadFuture = adapter.load(
        placement: const PlacementType('inter'),
        unit: unit,
        timeout: const Duration(seconds: 1),
        eventName: 'test',
      );
      await Future<void>.delayed(Duration.zero);
      await emit('interstitialAdDidFinishLoading', unit.id);
      final loaded = await loadFuture;
      expect(loaded.isSuccess, isTrue);
      expect(loaded.network, 'Mintegral');
      expect(loaded.estimatedRevenue, 4000.0);

      final showFuture = adapter.show(
        placement: const PlacementType('inter'),
        eventName: 'test',
        ad: loaded.ad!,
      );
      await Future<void>.delayed(Duration.zero);
      await emit('interstitialDidShowSucceed', unit.id);
      await emit('interstitialAdDidClose', unit.id);
      expect((await showFuture).shown, isTrue);

      final token = CancellationToken();
      final cancelledLoad = adapter.load(
        placement: const PlacementType('inter'),
        unit: unit,
        timeout: const Duration(seconds: 1),
        eventName: 'cancelled',
        cancellationToken: token,
        onLateAdLoaded: (_, _, _) =>
            fail('Cancelled load must not refill the cache'),
      );
      token.cancel();
      expect((await cancelledLoad).error, 'cancelled');
      final blockedAfterCancellation = await adapter.load(
        placement: const PlacementType('inter'),
        unit: unit,
        timeout: const Duration(seconds: 1),
        eventName: 'blocked_after_cancellation',
      );
      expect(blockedAfterCancellation.error, isA<StateError>());
      await emit('interstitialAdDidFinishLoading', unit.id);

      // 2. An expired load retains routing until its terminal SDK callback.
      final timedOut = await adapter.load(
        placement: const PlacementType('inter'),
        unit: unit,
        timeout: const Duration(milliseconds: 20),
        eventName: 'timeout_test',
        onLateAdLoaded: (_, _, _) =>
            fail('Expired ad must not refill the cache'),
      );
      expect(timedOut.error, isA<TimeoutException>());
      await Future<void>.delayed(const Duration(milliseconds: 60));

      final blocked = await adapter.load(
        placement: const PlacementType('inter'),
        unit: unit,
        timeout: const Duration(seconds: 1),
        eventName: 'retry_before_terminal_callback',
      );
      expect(blocked.error, isA<StateError>());
      await emit('interstitialAdDidFinishLoading', unit.id);

      final retryFuture = adapter.load(
        placement: const PlacementType('inter'),
        unit: unit,
        timeout: const Duration(seconds: 1),
        eventName: 'retry_after_terminal_callback',
      );
      await Future<void>.delayed(Duration.zero);
      await emit('interstitialAdDidFinishLoading', unit.id);
      final retried = await retryFuture;
      expect(retried.isSuccess, isTrue);
      adapter.dispose(retried.ad!);
    },
  );

  test(
    'TopOn fullscreen show allows synchronous recoverDismissedShow inside onAdShowed',
    () async {
      final hub = TopOnEventHub()..install();
      addTearDown(hub.dispose);
      final messenger = binding.defaultBinaryMessenger;
      const channel = AnythinkSdk.channel;
      messenger.setMockMethodCallHandler(channel, (call) async {
        if (call.method == 'getInterstitialValidAds') {
          return '[{"network_name":"Mintegral","publisher_revenue":0.004}]';
        }
        return '';
      });
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));

      Future<void> emit(String event, String placementId) async {
        await messenger.handlePlatformMessage(
          channel.name,
          channel.codec.encodeMethodCall(
            MethodCall('InterstitialCall', {
              'callbackName': event,
              'placementID': placementId,
              'requestMessage': 'succeed',
              'extraDic': const {'network_name': 'Mintegral'},
            }),
          ),
          (_) {},
        );
        await Future<void>.delayed(Duration.zero);
      }

      final adapter = TopOnFullscreenAdapter(
        type: AdType.interstitial,
        eventHub: hub,
      );
      const unit = AdUnitConfig(
        source: AdSource.topon,
        weight: 1,
        type: AdType.interstitial,
        id: 'topon-sync-recover',
      );
      final loadFuture = adapter.load(
        placement: const PlacementType('inter'),
        unit: unit,
        timeout: const Duration(seconds: 1),
        eventName: 'load',
      );
      await Future<void>.delayed(Duration.zero);
      await emit('interstitialAdDidFinishLoading', unit.id);
      final loaded = await loadFuture;
      expect(loaded.isSuccess, isTrue);

      final handle = loaded.ad! as TopOnFullscreenHandle;
      var syncRecover = false;
      var closedCount = 0;
      final callbacks = <AdRawCallback>[];
      final showing = adapter.show(
        placement: const PlacementType('inter'),
        eventName: 'show',
        ad: handle,
        onAdShowed: () => syncRecover = hub.recoverDismissedShow(unit.id),
        onClosed: () => closedCount++,
        onCallback: callbacks.add,
      );
      await emit('interstitialDidShowSucceed', unit.id);

      expect(syncRecover, isTrue);
      expect((await showing).shown, isTrue);
      expect(handle.disposed, isFalse);
      await emit('interstitialAdDidClose', unit.id);
      expect(handle.disposed, isTrue);
      expect(closedCount, 1);
      expect(callbacks.whereType<AdClosedCallback>(), hasLength(1));
    },
  );
}
