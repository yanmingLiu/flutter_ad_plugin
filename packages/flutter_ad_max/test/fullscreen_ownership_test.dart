import 'dart:async';

import 'package:applovin_max/applovin_max.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_ad_max/flutter_ad_max.dart';
// ignore: implementation_imports
import 'package:flutter_ad_max/src/ad_callbacks.dart';
// ignore: implementation_imports
import 'package:flutter_ad_max/src/ad_views.dart';
// ignore: implementation_imports
import 'package:flutter_ad_max/src/adapters.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('MAX banner routing preserves pending and bound owners', () {
    final registry = MaxRequestRegistry();
    MaxBannerHandle banner() => MaxBannerHandle(
      adUnitId: 'shared',
      adFormat: AdFormat.banner,
      isAdaptive: false,
      autoRefresh: false,
      placement: null,
      customData: null,
      extraParameters: null,
      localExtraParameters: null,
      width: null,
      height: null,
    );
    MaxError failure([AdViewId? id]) =>
        MaxError(ErrorCode.fromValue(-5001), 'load failed', id, null);
    final first = banner();
    final second = banner();

    expect(registry.registerBanner(first), isTrue);
    expect(registry.registerBanner(second), isFalse);
    expect(registry.bannerForFailure('shared', failure()), same(first));
    expect(registry.bindBannerId(first, 1), isTrue);

    expect(registry.registerBanner(second), isTrue);
    expect(registry.bannerForFailure('shared', failure()), isNull);
    expect(registry.bannerForFailure('shared', failure(1)), same(first));
    registry.unregisterBanner(first);
    final stale = failure(1);
    final early = failure(2);
    MaxError? delivered;
    second.onLoadFailed = (error) => delivered = error;
    registry.onBannerLoadFailed('shared', stale);
    registry.onBannerLoadFailed('shared', early);
    expect(delivered, isNull);
    expect(registry.bindBannerId(second, 2), isTrue);
    expect(delivered, same(early));

    expect(registry.bindBannerId(second, 2), isFalse);
    expect(registry.bannerForFailure('shared', failure(2)), isNull);

    MaxAd loaded(AdViewId id) => MaxAd(
      'shared',
      AdFormat.banner.value,
      id,
      'network',
      '',
      0,
      '',
      '',
      '',
      '',
      0,
      MaxAdWaterfallInfo('', '', [], 0),
      null,
      null,
    );
    final third = banner();
    expect(registry.registerBanner(third), isTrue);
    registry.onBannerLoaded(loaded(2));
    registry.onBannerLoaded(loaded(3));
    expect(third.loaded, isFalse);
    expect(registry.bindBannerId(third, 3), isTrue);
    expect(third.lastAd?.adViewId, 3);
  });

  test('MAX fullscreen forwards its SDK load revenue in micros', () async {
    final messenger =
        TestWidgetsFlutterBinding.ensureInitialized().defaultBinaryMessenger;
    const channel = MethodChannel('applovin_max');
    final hub = MaxEventHub();
    addTearDown(hub.dispose);
    messenger.setMockMethodCallHandler(channel, (_) async {
      hub.registry
          .fullscreenFor(AdType.interstitial, 'revenue-unit')!
          .emitLoaded(
            MaxAd(
              'revenue-unit',
              'INTER',
              null,
              'AppLovin',
              '',
              0.01,
              '',
              '',
              '',
              '',
              0,
              MaxAdWaterfallInfo('', '', [], 0),
              null,
              null,
            ),
          );
      return null;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));

    final result =
        await MaxFullscreenAdapter(
          type: AdType.interstitial,
          eventHub: hub,
        ).load(
          placement: const PlacementType('behavior'),
          unit: const AdUnitConfig(
            source: AdSource.max,
            type: AdType.interstitial,
            id: 'revenue-unit',
            weight: 1,
          ),
          timeout: const Duration(seconds: 1),
          eventName: 'test',
        );
    expect(result.isSuccess, isTrue);
    expect(result.estimatedRevenue, 10000);
    expect(result.network, 'AppLovin');
  });

  test('MAX debugger propagates native channel errors', () async {
    final binding = TestWidgetsFlutterBinding.ensureInitialized();
    final messenger = binding.defaultBinaryMessenger;
    const channel = MethodChannel('applovin_max');
    final platform = MaxPlatform(sdkKey: 'test-key');
    addTearDown(platform.dispose);
    messenger.setMockMethodCallHandler(channel, (call) async {
      expect(call.method, 'showMediationDebugger');
      throw PlatformException(code: 'debugger_unavailable');
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));

    await expectLater(
      platform.showMediationDebugger(),
      throwsA(
        isA<PlatformException>().having(
          (error) => error.code,
          'code',
          'debugger_unavailable',
        ),
      ),
    );
  });

  test('same MAX unit cannot overwrite the current callback owner', () async {
    final hub = MaxEventHub();
    final registry = hub.registry;
    MaxFullscreenHandle request() => MaxFullscreenHandle(
      type: AdType.interstitial,
      adUnitId: 'shared',
      placement: null,
      customData: null,
    );

    final first = request();
    final second = request();

    expect(registry.registerFullscreen(first), isTrue);
    expect(registry.registerFullscreen(second), isFalse);
    final adapter = MaxFullscreenAdapter(
      type: AdType.interstitial,
      eventHub: hub,
    );
    final conflictingLoad = await adapter.load(
      placement: const PlacementType('another_placement'),
      unit: const AdUnitConfig(
        source: AdSource.max,
        weight: 1,
        type: AdType.interstitial,
        id: 'shared',
      ),
      timeout: const Duration(seconds: 1),
      eventName: 'test',
    );
    expect(conflictingLoad.isSuccess, isFalse);
    expect(conflictingLoad.error.toString(), contains('already owned'));
    final conflictingShow = await adapter.show(
      placement: const PlacementType('another_placement'),
      eventName: 'test',
      ad: second,
    );
    expect(conflictingShow.errorReason, 'max_fullscreen_unit_busy');
    registry.unregisterFullscreen(second);
    expect(registry.fullscreenFor(AdType.interstitial, 'shared'), same(first));

    registry.unregisterFullscreen(first);
    expect(registry.registerFullscreen(second), isTrue);
    expect(registry.fullscreenFor(AdType.interstitial, 'shared'), same(second));
  });

  test(
    'filters invalid or negative MAX revenues from load and paid callbacks',
    () {
      MaxAd adWithRevenue(double revenue) => MaxAd(
        'unit-1',
        AdFormat.banner.value,
        null,
        'AppLovin',
        '',
        revenue,
        '',
        '',
        '',
        '',
        0,
        MaxAdWaterfallInfo('', '', [], 0),
        null,
        null,
      );

      final callbacks = <AdRawCallback>[];
      final fs = MaxFullscreenHandle(
        type: AdType.interstitial,
        adUnitId: 'unit-1',
        placement: null,
        customData: null,
      )..onCallback = callbacks.add;

      fs.emitLoaded(adWithRevenue(-1));
      expect(fs.estimatedRevenue, isNull);
      fs.emitPaid(adWithRevenue(-1));
      fs.emitPaid(adWithRevenue(double.nan));
      fs.emitPaid(adWithRevenue(double.infinity));
      expect(callbacks, isEmpty);

      fs.emitPaid(adWithRevenue(0.002));
      expect(callbacks.whereType<AdPaidCallback>().single.valueMicros, 2000.0);

      final banner = MaxBannerHandle(
        adUnitId: 'unit-1',
        adFormat: AdFormat.banner,
        isAdaptive: false,
        autoRefresh: false,
        placement: null,
        customData: null,
        extraParameters: null,
        localExtraParameters: null,
        width: null,
        height: null,
      )..onCallback = callbacks.add;
      banner.emitLoaded(adWithRevenue(double.nan));
      expect(banner.estimatedRevenue, isNull);
      banner.emitPaid(adWithRevenue(-0.5));
      expect(callbacks.whereType<AdPaidCallback>(), hasLength(1));

      final native = MaxNativeHandle(
        adUnitId: 'unit-1',
        controller: MaxNativeAdViewController(),
        placement: null,
        customData: null,
        extraParameters: null,
        localExtraParameters: null,
      )..onCallback = callbacks.add;
      addTearDown(native.dispose);
      native.emitLoaded(adWithRevenue(double.negativeInfinity));
      expect(native.estimatedRevenue, isNull);
      native.emitPaid(adWithRevenue(-1));
      expect(callbacks.whereType<AdPaidCallback>(), hasLength(1));
    },
  );

  testWidgets(
    'MaxNativeView falls back when mediaContentAspectRatio is 0 or non-finite',
    (tester) async {
      final handle = MaxNativeHandle(
        adUnitId: 'native-unit',
        controller: MaxNativeAdViewController(),
        placement: null,
        customData: null,
        extraParameters: null,
        localExtraParameters: null,
      );
      addTearDown(handle.dispose);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: MaxNativeView(handle: handle, height: 280)),
        ),
      );

      final adView = tester.widget<MaxNativeAdView>(
        find.byType(MaxNativeAdView),
      );
      for (final invalidRatio in [0.0, -2.0, double.nan, double.infinity]) {
        adView.listener?.onAdLoadedCallback(
          MaxAd(
            'native-unit',
            'NATIVE',
            null,
            'AppLovin',
            '',
            0.01,
            '',
            '',
            '',
            '',
            0,
            MaxAdWaterfallInfo('', '', [], 0),
            MaxNativeAd(
              null,
              null,
              null,
              null,
              null,
              invalidRatio,
              false,
              true,
              false,
            ),
            null,
          ),
        );
        await tester.pump();
        final aspect = tester.widget<AspectRatio>(find.byType(AspectRatio));
        expect(aspect.aspectRatio, greaterThan(0));
        expect(aspect.aspectRatio.isFinite, isTrue);
      }
    },
  );

  test(
    'MAX fullscreen retains callback ownership after the late cache window',
    () async {
      final binding = TestWidgetsFlutterBinding.ensureInitialized();
      final messenger = binding.defaultBinaryMessenger;
      const channel = MethodChannel('applovin_max');
      messenger.setMockMethodCallHandler(channel, (call) async => null);
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));

      final hub = MaxEventHub();
      addTearDown(hub.dispose);
      final adapter = MaxFullscreenAdapter(
        type: AdType.interstitial,
        eventHub: hub,
        lateLoadRetention: const Duration(milliseconds: 30),
      );
      const unit = AdUnitConfig(
        source: AdSource.max,
        weight: 1,
        type: AdType.interstitial,
        id: 'timeout-unit',
      );

      final first = await adapter.load(
        placement: const PlacementType('p1'),
        unit: unit,
        timeout: const Duration(milliseconds: 10),
        eventName: 'load1',
        onLateAdLoaded: (_, _, _) =>
            fail('Expired ad must not refill the cache'),
      );
      expect(first.error, isA<TimeoutException>());
      final owner = hub.registry.fullscreenFor(AdType.interstitial, unit.id)!;

      await Future<void>.delayed(const Duration(milliseconds: 60));
      final blocked = await adapter.load(
        placement: const PlacementType('p2'),
        unit: unit,
        timeout: const Duration(seconds: 1),
        eventName: 'blocked',
      );
      expect(blocked.error, isA<StateError>());
      expect(
        hub.registry.fullscreenFor(AdType.interstitial, unit.id),
        same(owner),
      );

      owner.emitLoaded(
        MaxAd(
          unit.id,
          'INTER',
          null,
          'AppLovin',
          '',
          0.01,
          '',
          '',
          '',
          '',
          0,
          MaxAdWaterfallInfo('', '', [], 0),
          null,
          null,
        ),
      );
      expect(owner.disposed, isTrue);
      expect(hub.registry.fullscreenFor(AdType.interstitial, unit.id), isNull);

      final token = CancellationToken();
      final cancelledLoad = adapter.load(
        placement: const PlacementType('p2'),
        unit: unit,
        timeout: const Duration(seconds: 1),
        eventName: 'cancelled',
        cancellationToken: token,
        onLateAdLoaded: (_, _, _) =>
            fail('Cancelled load must not refill the cache'),
      );
      final cancelledOwner = hub.registry.fullscreenFor(
        AdType.interstitial,
        unit.id,
      )!;
      token.cancel();
      expect((await cancelledLoad).error, 'cancelled');
      expect(
        hub.registry.fullscreenFor(AdType.interstitial, unit.id),
        same(cancelledOwner),
      );

      cancelledOwner.emitLoadFailed(
        MaxError(ErrorCode.fromValue(-5001), 'load failed', null, null),
      );
      expect(cancelledOwner.disposed, isTrue);
      expect(hub.registry.fullscreenFor(AdType.interstitial, unit.id), isNull);
    },
  );

  test(
    'MAX fullscreen show checks isReady and triggers showTimeout watchdog',
    () async {
      final binding = TestWidgetsFlutterBinding.ensureInitialized();
      final messenger = binding.defaultBinaryMessenger;
      const channel = MethodChannel('applovin_max');
      Future<bool>? pendingReady;
      var readyResponse = false;
      var showCalls = 0;
      messenger.setMockMethodCallHandler(channel, (call) async {
        if (call.method == 'isInterstitialReady') {
          return pendingReady ?? Future.value(readyResponse);
        }
        if (call.method == 'showInterstitial') {
          showCalls++;
          return null;
        }
        return null;
      });
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));

      final hub = MaxEventHub();
      addTearDown(hub.dispose);
      final adapter = MaxFullscreenAdapter(
        type: AdType.interstitial,
        eventHub: hub,
        showTimeout: const Duration(milliseconds: 40),
      );

      // 1. Not ready -> fails immediately without calling showInterstitial
      final notReadyHandle = MaxFullscreenHandle(
        type: AdType.interstitial,
        adUnitId: 'u-ready',
        placement: null,
        customData: null,
      );
      final notReadyCallbacks = <AdRawCallback>[];
      final notReadyResult = await adapter.show(
        placement: const PlacementType('p'),
        eventName: 'e',
        ad: notReadyHandle,
        onCallback: notReadyCallbacks.add,
      );
      expect(notReadyResult.shown, isFalse);
      expect(notReadyResult.errorReason, 'ad_not_ready');
      expect(showCalls, 0);
      expect(notReadyCallbacks.whereType<AdShowFailedCallback>(), hasLength(1));
      expect(
        hub.registry.fullscreenFor(AdType.interstitial, 'u-ready'),
        isNull,
      );

      pendingReady = Completer<bool>().future;
      final resultWithoutReadinessReply = await adapter.show(
        placement: const PlacementType('p'),
        eventName: 'e',
        ad: MaxFullscreenHandle(
          type: AdType.interstitial,
          adUnitId: 'u-no-readiness-reply',
          placement: null,
          customData: null,
        ),
      );
      expect(resultWithoutReadinessReply.error, isA<TimeoutException>());
      expect(showCalls, 0);
      pendingReady = null;

      // 2. Ready, SDK never fires displayed/hidden -> watchdog fires show_timeout
      readyResponse = true;
      final hungHandle = MaxFullscreenHandle(
        type: AdType.interstitial,
        adUnitId: 'u-hung',
        placement: null,
        customData: null,
      );
      final hungCallbacks = <AdRawCallback>[];
      var hungClosed = 0;
      final hungResult = await adapter.show(
        placement: const PlacementType('p'),
        eventName: 'e',
        ad: hungHandle,
        onClosed: () => hungClosed++,
        onCallback: hungCallbacks.add,
      );
      expect(hungResult.shown, isFalse);
      expect(hungResult.errorReason, 'show_timeout');
      expect(showCalls, 1);
      expect(hungCallbacks.whereType<AdShowFailedCallback>(), hasLength(1));
      expect(hungHandle.disposed, isFalse);
      adapter.dispose(hungHandle);
      expect(hungHandle.disposed, isFalse);
      expect(
        hub.registry.fullscreenFor(AdType.interstitial, 'u-hung'),
        same(hungHandle),
      );
      final staleHiddenAd = MaxAd(
        'u-hung',
        'INTER',
        null,
        'AppLovin',
        '',
        0.01,
        '',
        '',
        '',
        '',
        0,
        MaxAdWaterfallInfo('', '', [], 0),
        null,
        null,
      );
      hungHandle.emitHidden(staleHiddenAd);
      expect(hungHandle.disposed, isTrue);
      expect(hungClosed, 0);
      expect(hub.registry.fullscreenFor(AdType.interstitial, 'u-hung'), isNull);

      // 3. Once onDisplayed arrives, watchdog is cancelled and ad can stay open
      // longer than showTimeout before closing normally.
      final normalHandle = MaxFullscreenHandle(
        type: AdType.interstitial,
        adUnitId: 'u-normal',
        placement: null,
        customData: null,
      );
      expect(hub.registry.registerFullscreen(normalHandle), isTrue);
      final callbacks = <AdRawCallback>[];
      var normalClosed = 0;
      final showFuture = adapter.show(
        placement: const PlacementType('p'),
        eventName: 'e',
        ad: normalHandle,
        onClosed: () => normalClosed++,
        onCallback: callbacks.add,
      );
      await Future<void>.delayed(const Duration(milliseconds: 10));
      final displayedAd = MaxAd(
        'u-normal',
        'INTER',
        null,
        'AppLovin',
        '',
        0.01,
        '',
        '',
        '',
        '',
        0,
        MaxAdWaterfallInfo('', '', [], 0),
        null,
        null,
      );
      normalHandle.emitDisplayed(displayedAd);
      await Future<void>.delayed(const Duration(milliseconds: 70));
      expect(
        hub.recoverDismissedShow(AdType.interstitial, normalHandle.adUnitId),
        isTrue,
      );
      expect((await showFuture).shown, isTrue);
      expect(normalHandle.disposed, isFalse);
      adapter.dispose(normalHandle);
      expect(normalHandle.disposed, isFalse);
      expect(callbacks.whereType<AdClosedCallback>(), hasLength(1));
      expect(
        hub.recoverDismissedShow(AdType.interstitial, normalHandle.adUnitId),
        isFalse,
      );
      normalHandle.emitHidden(displayedAd);
      expect(normalHandle.disposed, isTrue);
      expect(normalClosed, 1);
      expect(callbacks.whereType<AdClosedCallback>(), hasLength(1));

      final disposedHandle = MaxFullscreenHandle(
        type: AdType.interstitial,
        adUnitId: 'dispose-while-showing',
        placement: null,
        customData: null,
      );
      var displayedBeforeDispose = false;
      final pendingShow = adapter.show(
        placement: const PlacementType('p'),
        eventName: 'dispose',
        ad: disposedHandle,
        onAdShowed: () => displayedBeforeDispose = true,
      );
      await Future<void>.delayed(Duration.zero);
      disposedHandle.emitDisplayed(displayedAd);
      expect(displayedBeforeDispose, isTrue);
      hub.dispose();
      final disposedResult = await pendingShow.timeout(
        const Duration(seconds: 1),
      );
      expect(disposedResult.errorReason, 'max_show_disposed');
    },
  );

  test(
    'MAX banner timeout does not hang when preloadWidgetAdView stays pending',
    () async {
      final binding = TestWidgetsFlutterBinding.ensureInitialized();
      final messenger = binding.defaultBinaryMessenger;
      const channel = MethodChannel('applovin_max');
      final preloadCompleter = Completer<int?>();
      final destroyedIds = <int>[];
      messenger.setMockMethodCallHandler(channel, (call) async {
        if (call.method == 'preloadWidgetAdView') {
          return preloadCompleter.future;
        }
        if (call.method == 'destroyWidgetAdView') {
          final args = Map<Object?, Object?>.from(call.arguments as Map);
          destroyedIds.add((args['ad_view_id'] ?? args['adViewId']) as int);
          return null;
        }
        return null;
      });
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));

      final hub = MaxEventHub()..install();
      addTearDown(hub.dispose);
      final adapter = MaxBannerAdapter(
        eventHub: hub,
        lateLoadRetention: const Duration(milliseconds: 30),
      );

      final result = await adapter
          .prepare(
            placement: const PlacementType('banner'),
            unit: const AdUnitConfig(
              source: AdSource.max,
              weight: 1,
              type: AdType.banner,
              id: 'hung-banner',
            ),
            timeout: const Duration(milliseconds: 20),
            eventName: 'e',
          )
          .timeout(const Duration(milliseconds: 200));

      expect(result.isSuccess, isFalse);
      expect(result.error, isA<TimeoutException>());

      // 等留存窗口过期使 handle 销毁，再迟到返回 adViewId，应主动清理视图避免泄露。
      await Future<void>.delayed(const Duration(milliseconds: 50));
      preloadCompleter.complete(77);
      await Future<void>.delayed(Duration.zero);
      expect(destroyedIds, [77]);
    },
  );

  test(
    'MAX fullscreen show allows synchronous recoverDismissedShow inside onAdShowed',
    () async {
      final binding = TestWidgetsFlutterBinding.ensureInitialized();
      final messenger = binding.defaultBinaryMessenger;
      const channel = MethodChannel('applovin_max');
      messenger.setMockMethodCallHandler(channel, (call) async {
        if (call.method == 'isInterstitialReady') return true;
        return null;
      });
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));

      final hub = MaxEventHub();
      addTearDown(hub.dispose);
      final adapter = MaxFullscreenAdapter(
        type: AdType.interstitial,
        eventHub: hub,
      );
      final handle = MaxFullscreenHandle(
        type: AdType.interstitial,
        adUnitId: 'u-sync-recover',
        placement: null,
        customData: null,
      );
      expect(hub.registry.registerFullscreen(handle), isTrue);

      var recoverResult = false;
      var closedCount = 0;
      final callbacks = <AdRawCallback>[];
      final showFuture = adapter.show(
        placement: const PlacementType('p'),
        eventName: 'e',
        ad: handle,
        onAdShowed: () {
          recoverResult = hub.recoverDismissedShow(
            AdType.interstitial,
            handle.adUnitId,
          );
        },
        onClosed: () => closedCount++,
        onCallback: callbacks.add,
      );

      await Future<void>.delayed(Duration.zero);
      final ad = MaxAd(
        'u-sync-recover',
        'INTER',
        null,
        'AppLovin',
        '',
        0.01,
        '',
        '',
        '',
        '',
        0,
        MaxAdWaterfallInfo('', '', [], 0),
        null,
        null,
      );
      handle.emitDisplayed(ad);

      expect(recoverResult, isTrue);
      expect((await showFuture).shown, isTrue);
      expect(handle.disposed, isFalse);
      handle.emitHidden(ad);
      expect(handle.disposed, isTrue);
      expect(closedCount, 1);
      expect(callbacks.whereType<AdClosedCallback>(), hasLength(1));
    },
  );
}
