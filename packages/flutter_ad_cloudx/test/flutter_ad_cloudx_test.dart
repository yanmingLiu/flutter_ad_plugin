import 'dart:async';

import 'package:cloudx_flutter/cloudx.dart';
import 'package:flutter_ad_cloudx/flutter_ad_cloudx.dart';
// ignore: implementation_imports
import 'package:flutter_ad_cloudx/src/ad_callbacks.dart';
// ignore: implementation_imports
import 'package:flutter_ad_cloudx/src/configuration.dart';
// ignore: implementation_imports
import 'package:flutter_ad_cloudx/src/gateway.dart';
import 'package:flutter_test/flutter_test.dart';

class _FakeCloudXGateway implements CloudXGateway {
  CloudXInitializationResult initializeResult =
      const CloudXInitializationResult(success: true);
  Object? initializeError;
  String version = '3.13.0';
  bool debuggerResult = true;
  bool ready = true;
  CloudXLogLevel? minLogLevel;
  bool? hasUserConsent;
  bool? doNotSell;

  final List<String> calls = [];
  final List<String> destroyedUnits = [];
  final Map<String, String?> shownPlacements = {};

  CloudXInterstitialListener? interstitialListener;
  CloudXRewardedListener? rewardedListener;

  int initializeCalls = 0;

  CloudXAd _ad(
    String unitId, {
    String network = 'meta',
    double revenue = 0.003,
    String? placement,
    CloudXAdFormat format = CloudXAdFormat.interstitial,
  }) {
    return CloudXAd(
      adUnitId: unitId,
      adFormat: format,
      networkName: network,
      revenue: revenue,
      placement: placement,
    );
  }

  @override
  Future<CloudXInitializationResult> initialize({
    required String appKey,
  }) async {
    initializeCalls++;
    if (initializeError != null) throw initializeError!;
    return initializeResult;
  }

  @override
  Future<String> getVersion() async => version;

  @override
  void setMinLogLevel(CloudXLogLevel level) => minLogLevel = level;

  @override
  void setHasUserConsent(bool? value) => hasUserConsent = value;

  @override
  void setDoNotSell(bool? value) => doNotSell = value;

  @override
  Future<bool> showMediationDebugger() async => debuggerResult;

  @override
  void setInterstitialListener(CloudXInterstitialListener? listener) {
    interstitialListener = listener;
  }

  @override
  void setRewardedListener(CloudXRewardedListener? listener) {
    rewardedListener = listener;
  }

  @override
  void loadInterstitial({required String adUnitId}) {
    calls.add('loadInterstitial:$adUnitId');
  }

  @override
  void loadRewarded({required String adUnitId}) {
    calls.add('loadRewarded:$adUnitId');
  }

  @override
  Future<bool> isInterstitialReady({required String adUnitId}) async => ready;

  @override
  Future<bool> isRewardedReady({required String adUnitId}) async => ready;

  @override
  void showInterstitial({required String adUnitId, String? placement}) {
    calls.add('showInterstitial:$adUnitId');
    shownPlacements[adUnitId] = placement;
  }

  @override
  void showRewarded({required String adUnitId, String? placement}) {
    calls.add('showRewarded:$adUnitId');
    shownPlacements[adUnitId] = placement;
  }

  @override
  void destroyInterstitial({required String adUnitId}) {
    calls.add('destroyInterstitial:$adUnitId');
    destroyedUnits.add(adUnitId);
  }

  @override
  void destroyRewarded({required String adUnitId}) {
    calls.add('destroyRewarded:$adUnitId');
    destroyedUnits.add(adUnitId);
  }

  void emitInterstitialLoaded(
    String unitId, {
    String network = 'meta',
    double revenue = 0.003,
  }) {
    interstitialListener!.onAdLoaded(
      _ad(unitId, network: network, revenue: revenue),
    );
  }

  void emitInterstitialLoadFailed(
    String unitId, {
    int code = 302,
    String message = 'no fill',
  }) {
    interstitialListener!.onAdLoadFailed(
      unitId,
      CloudXError(code: code, codeName: 'NO_FILL', message: message),
    );
  }

  void emitInterstitialDisplayed(String unitId, {String? placement}) {
    interstitialListener!.onAdDisplayed(_ad(unitId, placement: placement));
  }

  void emitInterstitialClicked(String unitId, {String? placement}) {
    interstitialListener!.onAdClicked(_ad(unitId, placement: placement));
  }

  void emitInterstitialRevenue(
    String unitId, {
    double revenue = 0.003,
    String network = 'meta',
    String? placement,
  }) {
    interstitialListener!.onAdRevenuePaid?.call(
      _ad(unitId, network: network, revenue: revenue, placement: placement),
    );
  }

  void emitInterstitialHidden(String unitId, {String? placement}) {
    interstitialListener!.onAdHidden(_ad(unitId, placement: placement));
  }

  void emitInterstitialDisplayFailed(
    String unitId, {
    int code = 400,
    String message = 'display failed',
  }) {
    interstitialListener!.onAdDisplayFailed(
      _ad(unitId),
      CloudXError(code: code, message: message),
    );
  }

  void emitInterstitialExpiredReloaded(
    String unitId, {
    String network = 'meta',
    double revenue = 0.005,
  }) {
    interstitialListener!.onExpiredAdReloaded?.call(
      _ad(unitId, revenue: 0.001),
      _ad(unitId, network: network, revenue: revenue),
    );
  }

  void emitRewardedLoaded(
    String unitId, {
    String network = 'meta',
    double revenue = 0.004,
  }) {
    rewardedListener!.onAdLoaded(
      _ad(
        unitId,
        network: network,
        revenue: revenue,
        format: CloudXAdFormat.rewarded,
      ),
    );
  }

  void emitRewardedDisplayed(String unitId, {String? placement}) {
    rewardedListener!.onAdDisplayed(
      _ad(unitId, placement: placement, format: CloudXAdFormat.rewarded),
    );
  }

  void emitRewardedReward(
    String unitId, {
    int amount = 10,
    String label = 'coins',
    String? placement,
  }) {
    rewardedListener!.onAdReceivedReward(
      _ad(unitId, placement: placement, format: CloudXAdFormat.rewarded),
      CloudXReward(amount: amount, label: label),
    );
  }

  void emitRewardedRevenue(
    String unitId, {
    double revenue = 0.004,
    String? placement,
  }) {
    rewardedListener!.onAdRevenuePaid?.call(
      _ad(
        unitId,
        revenue: revenue,
        placement: placement,
        format: CloudXAdFormat.rewarded,
      ),
    );
  }

  void emitRewardedHidden(String unitId, {String? placement}) {
    rewardedListener!.onAdHidden(
      _ad(unitId, placement: placement, format: CloudXAdFormat.rewarded),
    );
  }
}

CloudXPlatform _platform(
  _FakeCloudXGateway gateway, {
  CloudXPrivacyConfig? privacy,
  bool logEnabled = false,
  Duration retention = const Duration(seconds: 30),
  Duration watchdog = const Duration(seconds: 10),
}) {
  return CloudXPlatform(
    appKey: 'app-key',
    gateway: gateway,
    privacy: privacy,
    logEnabled: logEnabled,
    lateRevenueRetention: retention,
    displayWatchdog: watchdog,
  );
}

AdUnitConfig _unit(AdType type, String id) =>
    AdUnitConfig(source: AdSource.cloudx, weight: 1, type: type, id: id);

FullscreenAdAdapter _adapter(CloudXPlatform platform, AdType type) {
  return platform.fullscreenAdapters.firstWhere(
    (adapter) => adapter.type == type,
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('CloudXPlatform configuration & initialization', () {
    test(
      'enforces single live instance and exposes only fullscreen formats',
      () {
        final gateway = _FakeCloudXGateway();
        expect(
          () => _platform(gateway, retention: const Duration(seconds: -1)),
          throwsArgumentError,
        );
        expect(
          () => _platform(gateway, watchdog: Duration.zero),
          throwsArgumentError,
        );

        final first = _platform(gateway);
        expect(() => _platform(gateway), throwsStateError);
        first.dispose();

        final second = _platform(gateway);
        addTearDown(second.dispose);
        expect(second.source, AdSource.cloudx);
        expect(second.inlineAdapters, isEmpty);
        expect(second.fullscreenAdapters.map((a) => a.type), [
          AdType.interstitial,
          AdType.rewarded,
        ]);
        expect(second.bannerWidget(Object()), isNull);
        expect(second.nativeWidget(Object()), isNull);
      },
    );

    test('applies privacy, log level and version only on init', () async {
      final gateway = _FakeCloudXGateway();
      final platform = _platform(
        gateway,
        logEnabled: true,
        privacy: const CloudXPrivacyConfig(
          hasUserConsent: true,
          doNotSell: false,
        ),
      );
      addTearDown(platform.dispose);

      expect(gateway.minLogLevel, isNull);
      expect(gateway.hasUserConsent, isNull);

      await platform.init();
      expect(gateway.minLogLevel, CloudXLogLevel.verbose);
      expect(gateway.hasUserConsent, isTrue);
      expect(gateway.doNotSell, isFalse);
      expect(
        platform.initializationStatus.state,
        AdInitializationState.succeeded,
      );
      expect(platform.sdkVersion, '3.13.0');
      expect(await platform.showDebugger(), isTrue);
    });

    test(
      'leaves privacy untouched when unset and retries after failure',
      () async {
        final gateway = _FakeCloudXGateway()
          ..initializeResult = const CloudXInitializationResult(
            success: false,
            errorCode: 203,
            errorCodeName: 'INVALID_APP_KEY',
            message: 'bad app key',
          );
        final platform = _platform(gateway);
        addTearDown(platform.dispose);

        await expectLater(platform.init(), throwsA(isA<CloudXAdError>()));
        expect(
          platform.initializationStatus.state,
          AdInitializationState.failed,
        );
        expect(gateway.hasUserConsent, isNull);
        expect(gateway.doNotSell, isNull);
        expect(gateway.initializeCalls, 1);

        gateway.initializeResult = const CloudXInitializationResult(
          success: true,
        );
        await platform.init();
        expect(
          platform.initializationStatus.state,
          AdInitializationState.succeeded,
        );
        expect(gateway.initializeCalls, 2);
      },
    );
  });

  group('CloudX revenue parsing', () {
    test('converts once and preserves valid zero', () {
      expect(parseCloudXRevenueMicros(0.003), 3000.0);
      expect(parseCloudXRevenueMicros('0.003'), 3000.0);
      expect(parseCloudXRevenueMicros(0), 0.0);
      expect(parseCloudXRevenueMicros('0'), 0.0);
    });

    test('rejects null, empty, negative and non-finite values', () {
      expect(parseCloudXRevenueMicros(null), isNull);
      expect(parseCloudXRevenueMicros(''), isNull);
      expect(parseCloudXRevenueMicros('-1'), isNull);
      expect(parseCloudXRevenueMicros(-0.1), isNull);
      expect(parseCloudXRevenueMicros(double.nan), isNull);
      expect(parseCloudXRevenueMicros(double.infinity), isNull);
      expect(parseCloudXRevenueMicros('not-a-number'), isNull);
    });
  });

  group('CloudX load lifecycle', () {
    testWidgets('loads interstitial with network and estimated revenue', (
      tester,
    ) async {
      final gateway = _FakeCloudXGateway();
      final platform = _platform(gateway);
      addTearDown(platform.dispose);
      await platform.init();

      final adapter = _adapter(platform, AdType.interstitial);
      final future = adapter.load(
        placement: const PlacementType('behavior'),
        unit: _unit(AdType.interstitial, 'unit-i'),
        timeout: const Duration(seconds: 2),
        eventName: 'test',
      );
      await tester.pump();
      expect(gateway.calls, contains('loadInterstitial:unit-i'));

      gateway.emitInterstitialLoaded('unit-i', network: 'meta', revenue: 0.003);
      final result = await future;
      expect(result.isSuccess, isTrue);
      expect(result.network, 'meta');
      expect(result.estimatedRevenue, 3000.0);
    });

    testWidgets('loads rewarded and only registers reward callbacks', (
      tester,
    ) async {
      final gateway = _FakeCloudXGateway();
      final platform = _platform(gateway);
      addTearDown(platform.dispose);
      await platform.init();

      final adapter = _adapter(platform, AdType.rewarded);
      final future = adapter.load(
        placement: const PlacementType('level_h'),
        unit: _unit(AdType.rewarded, 'unit-r'),
        timeout: const Duration(seconds: 2),
        eventName: 'test',
      );
      await tester.pump();
      expect(gateway.calls, contains('loadRewarded:unit-r'));

      gateway.emitRewardedLoaded('unit-r');
      final result = await future;
      expect(result.isSuccess, isTrue);
      expect(result.network, 'meta');
    });

    testWidgets('reports load failure, timeout and late-load cleanup', (
      tester,
    ) async {
      final gateway = _FakeCloudXGateway();
      final platform = _platform(gateway);
      addTearDown(platform.dispose);
      await platform.init();
      final adapter = _adapter(platform, AdType.interstitial);

      final failedFuture = adapter.load(
        placement: const PlacementType('behavior'),
        unit: _unit(AdType.interstitial, 'unit-i'),
        timeout: const Duration(seconds: 2),
        eventName: 'test',
      );
      await tester.pump();
      gateway.emitInterstitialLoadFailed('unit-i', message: 'no fill');
      final failed = await failedFuture;
      expect(failed.isSuccess, isFalse);
      expect(failed.error, isA<CloudXAdError>());
      expect(gateway.destroyedUnits, contains('unit-i'));

      final timeoutFuture = adapter.load(
        placement: const PlacementType('behavior'),
        unit: _unit(AdType.interstitial, 'unit-timeout'),
        timeout: const Duration(seconds: 1),
        eventName: 'test',
      );
      await tester.pump();
      await tester.pump(const Duration(seconds: 2));
      final timedOut = await timeoutFuture;
      expect(timedOut.error, isA<TimeoutException>());
      expect(gateway.destroyedUnits, isNot(contains('unit-timeout')));
      Future<AdLoadResult<Object>> retry() => adapter.load(
        placement: const PlacementType('behavior'),
        unit: _unit(AdType.interstitial, 'unit-timeout'),
        timeout: const Duration(seconds: 2),
        eventName: 'retry',
      );
      expect((await retry()).isSuccess, isFalse);
      expect(
        gateway.calls.where((call) => call == 'loadInterstitial:unit-timeout'),
        hasLength(1),
      );

      gateway.emitInterstitialLoaded('unit-timeout');
      await tester.pump();
      // A late load after timeout is destroyed, not cached.
      expect(
        gateway.destroyedUnits.where((u) => u == 'unit-timeout'),
        hasLength(1),
      );
      final recovered = retry();
      await tester.pump();
      gateway.emitInterstitialLoaded('unit-timeout');
      expect((await recovered).isSuccess, isTrue);
      gateway.emitInterstitialLoaded('unit-timeout');
      expect(
        gateway.destroyedUnits.where((u) => u == 'unit-timeout'),
        hasLength(1),
      );
    });

    testWidgets('returns a late ad to the same request after timeout', (
      tester,
    ) async {
      final gateway = _FakeCloudXGateway();
      final platform = _platform(gateway);
      addTearDown(platform.dispose);
      await platform.init();
      final adapter = _adapter(platform, AdType.interstitial);
      final lateAds = <Object>[];

      final result = adapter.load(
        placement: const PlacementType('behavior'),
        unit: _unit(AdType.interstitial, 'unit-i'),
        timeout: const Duration(seconds: 1),
        eventName: 'test',
        onLateAdLoaded: (ad, _, _) => lateAds.add(ad),
      );
      await tester.pump(const Duration(seconds: 2));
      expect((await result).error, isA<TimeoutException>());
      gateway.emitInterstitialLoaded('unit-i');
      gateway.emitInterstitialLoaded('unit-i');
      expect(lateAds.single, isA<CloudXAdHandle>());
      expect(gateway.destroyedUnits, isEmpty);
    });

    testWidgets(
      'rejects concurrent loads for the same unit and blocks while unconsumed',
      (tester) async {
        final gateway = _FakeCloudXGateway();
        final platform = _platform(gateway);
        addTearDown(platform.dispose);
        await platform.init();
        final adapter = _adapter(platform, AdType.interstitial);

        final first = adapter.load(
          placement: const PlacementType('behavior'),
          unit: _unit(AdType.interstitial, 'unit-i'),
          timeout: const Duration(seconds: 2),
          eventName: 'test',
        );
        await tester.pump();
        final second = await adapter.load(
          placement: const PlacementType('behavior'),
          unit: _unit(AdType.interstitial, 'unit-i'),
          timeout: const Duration(seconds: 2),
          eventName: 'test',
        );
        expect(second.isSuccess, isFalse);

        gateway.emitInterstitialLoaded('unit-i');
        await first;

        final third = await adapter.load(
          placement: const PlacementType('behavior'),
          unit: _unit(AdType.interstitial, 'unit-i'),
          timeout: const Duration(seconds: 2),
          eventName: 'test',
        );
        expect(third.isSuccess, isFalse);
      },
    );

    testWidgets('cancellation drains the in-flight request before reuse', (
      tester,
    ) async {
      final gateway = _FakeCloudXGateway();
      final platform = _platform(gateway);
      addTearDown(platform.dispose);
      await platform.init();
      final adapter = _adapter(platform, AdType.interstitial);
      final token = CancellationToken();

      final future = adapter.load(
        placement: const PlacementType('behavior'),
        unit: _unit(AdType.interstitial, 'unit-i'),
        timeout: const Duration(seconds: 2),
        eventName: 'test',
        cancellationToken: token,
      );
      await tester.pump();
      token.cancel();
      final result = await future;
      expect(result.error, 'cancelled');
      expect(gateway.destroyedUnits, isEmpty);
      gateway.emitInterstitialLoadFailed('unit-i');
      expect(gateway.destroyedUnits, contains('unit-i'));
    });
  });

  group('CloudX show lifecycle', () {
    Future<CloudXAdHandle> loadInterstitial(
      WidgetTester tester,
      _FakeCloudXGateway gateway,
      CloudXPlatform platform, {
      String unit = 'unit-i',
    }) async {
      final adapter = _adapter(platform, AdType.interstitial);
      final future = adapter.load(
        placement: const PlacementType('behavior'),
        unit: _unit(AdType.interstitial, unit),
        timeout: const Duration(seconds: 2),
        eventName: 'test',
      );
      await tester.pump();
      gateway.emitInterstitialLoaded(unit);
      final result = await future;
      return result.ad! as CloudXAdHandle;
    }

    testWidgets('rejects a show from a handle that does not own its unit', (
      tester,
    ) async {
      final gateway = _FakeCloudXGateway();
      final platform = _platform(gateway);
      addTearDown(platform.dispose);
      await platform.init();
      final adapter = _adapter(platform, AdType.interstitial);
      final owner = await loadInterstitial(tester, gateway, platform);

      final result = await adapter.show(
        placement: const PlacementType('behavior'),
        eventName: 'test',
        ad: CloudXAdHandle(
          adHandle: 'unregistered',
          type: owner.type,
          adUnitId: owner.adUnitId,
        ),
      );

      expect(result.errorReason, 'invalid_cloudx_fullscreen_handle');
      expect(gateway.shownPlacements, isEmpty);
      expect(owner.disposed, isFalse);
    });

    testWidgets('shows, forwards click/revenue and closes once', (
      tester,
    ) async {
      final gateway = _FakeCloudXGateway();
      final platform = _platform(gateway);
      addTearDown(platform.dispose);
      await platform.init();
      final adapter = _adapter(platform, AdType.interstitial);
      final handle = await loadInterstitial(tester, gateway, platform);
      final callbacks = <AdRawCallback>[];

      final showFuture = adapter.show(
        placement: const PlacementType('behavior'),
        eventName: 'test',
        ad: handle,
        onCallback: callbacks.add,
      );
      await tester.pump();
      expect(gateway.shownPlacements['unit-i'], startsWith('behavior:'));

      gateway.emitInterstitialDisplayed(
        'unit-i',
        placement: gateway.shownPlacements['unit-i'],
      );
      gateway.emitInterstitialClicked(
        'unit-i',
        placement: gateway.shownPlacements['unit-i'],
      );
      gateway.emitInterstitialRevenue(
        'unit-i',
        revenue: 0.003,
        placement: gateway.shownPlacements['unit-i'],
      );
      gateway.emitInterstitialHidden(
        'unit-i',
        placement: gateway.shownPlacements['unit-i'],
      );

      final result = await showFuture;
      expect(result.shown, isTrue);
      expect(callbacks.whereType<AdShowedCallback>(), hasLength(1));
      expect(callbacks.whereType<AdClickedCallback>(), hasLength(1));
      expect(callbacks.whereType<AdPaidCallback>().single.valueMicros, 3000.0);
      expect(callbacks.whereType<AdPaidCallback>().single.currencyCode, 'USD');
      expect(callbacks.whereType<AdClosedCallback>(), hasLength(1));
      expect(gateway.destroyedUnits, contains('unit-i'));
      platform.dispose();
    });

    testWidgets('handles not-ready and display-failed paths', (tester) async {
      final gateway = _FakeCloudXGateway();
      final platform = _platform(gateway);
      addTearDown(platform.dispose);
      await platform.init();
      final adapter = _adapter(platform, AdType.interstitial);

      final firstHandle = await loadInterstitial(tester, gateway, platform);
      gateway.ready = false;
      final notReadyCallbacks = <AdRawCallback>[];
      final notReady = await adapter.show(
        placement: const PlacementType('behavior'),
        eventName: 'test',
        ad: firstHandle,
        onCallback: notReadyCallbacks.add,
      );
      expect(notReady.shown, isFalse);
      expect(notReady.errorReason, 'ad_not_ready');
      expect(notReadyCallbacks.whereType<AdShowFailedCallback>(), hasLength(1));

      gateway.ready = true;
      final secondHandle = await loadInterstitial(
        tester,
        gateway,
        platform,
        unit: 'unit-2',
      );
      final failedCallbacks = <AdRawCallback>[];
      final showFuture = adapter.show(
        placement: const PlacementType('behavior'),
        eventName: 'test',
        ad: secondHandle,
        onCallback: failedCallbacks.add,
      );
      await tester.pump();
      gateway.emitInterstitialDisplayFailed(
        'unit-2',
        code: 400,
        message: 'display failed',
      );
      final failed = await showFuture;
      expect(failed.shown, isFalse);
      expect(failed.errorReason, 'display failed');
      expect(failedCallbacks.whereType<AdShowFailedCallback>(), hasLength(1));
      expect(gateway.destroyedUnits, contains('unit-2'));
    });

    testWidgets('watchdog completes a show with no SDK callback', (
      tester,
    ) async {
      final gateway = _FakeCloudXGateway();
      final platform = _platform(gateway, watchdog: const Duration(seconds: 3));
      addTearDown(platform.dispose);
      await platform.init();
      final adapter = _adapter(platform, AdType.interstitial);
      final handle = await loadInterstitial(tester, gateway, platform);
      final callbacks = <AdRawCallback>[];

      final showFuture = adapter.show(
        placement: const PlacementType('behavior'),
        eventName: 'test',
        ad: handle,
        onCallback: callbacks.add,
      );
      await tester.pump();
      await tester.pump(const Duration(seconds: 4));

      final result = await showFuture;
      expect(result.shown, isFalse);
      expect(result.errorReason, 'cloudx_show_timeout');
      expect(callbacks.whereType<AdShowFailedCallback>(), hasLength(1));
      expect(gateway.destroyedUnits, contains('unit-i'));
    });

    testWidgets('dedups repeated events and ignores reward after hidden', (
      tester,
    ) async {
      final gateway = _FakeCloudXGateway();
      final platform = _platform(gateway);
      addTearDown(platform.dispose);
      await platform.init();
      final adapter = _adapter(platform, AdType.rewarded);

      final loadFuture = adapter.load(
        placement: const PlacementType('level_h'),
        unit: _unit(AdType.rewarded, 'unit-r'),
        timeout: const Duration(seconds: 2),
        eventName: 'test',
      );
      await tester.pump();
      gateway.emitRewardedLoaded('unit-r');
      final handle = (await loadFuture).ad! as CloudXAdHandle;
      final callbacks = <AdRawCallback>[];

      final showFuture = adapter.show(
        placement: const PlacementType('level_h'),
        eventName: 'test',
        ad: handle,
        onCallback: callbacks.add,
      );
      await tester.pump();

      gateway.emitRewardedDisplayed(
        'unit-r',
        placement: gateway.shownPlacements['unit-r'],
      );
      gateway.emitRewardedDisplayed(
        'unit-r',
        placement: gateway.shownPlacements['unit-r'],
      );
      gateway.emitRewardedReward('unit-r', amount: 10, label: 'coins');
      gateway.emitRewardedReward('unit-r', amount: 10, label: 'coins');
      gateway.emitRewardedRevenue(
        'unit-r',
        placement: gateway.shownPlacements['unit-r'],
      );
      gateway.emitRewardedRevenue(
        'unit-r',
        placement: gateway.shownPlacements['unit-r'],
      );
      gateway.emitRewardedHidden(
        'unit-r',
        placement: gateway.shownPlacements['unit-r'],
      );
      gateway.emitRewardedReward('unit-r', amount: 10, label: 'coins');

      final result = await showFuture;
      expect(result.shown, isTrue);
      expect(callbacks.whereType<AdShowedCallback>(), hasLength(1));
      expect(callbacks.whereType<AdRewardedCallback>(), hasLength(1));
      expect(callbacks.whereType<AdRewardedCallback>().single.amount, 10);
      expect(callbacks.whereType<AdRewardedCallback>().single.label, 'coins');
      expect(callbacks.whereType<AdPaidCallback>(), hasLength(1));
      expect(callbacks.whereType<AdClosedCallback>(), hasLength(1));
      platform.dispose();
    });

    testWidgets('attributes late revenue while the next show is active', (
      tester,
    ) async {
      final gateway = _FakeCloudXGateway();
      final platform = _platform(gateway);
      addTearDown(platform.dispose);
      await platform.init();
      final adapter = _adapter(platform, AdType.interstitial);
      final first = <AdRawCallback>[];
      final second = <AdRawCallback>[];

      Future<AdShowResult> show(
        CloudXAdHandle handle,
        List<AdRawCallback> events,
      ) => adapter.show(
        placement: const PlacementType('behavior'),
        eventName: 'test',
        ad: handle,
        onCallback: events.add,
      );

      final firstHandle = await loadInterstitial(tester, gateway, platform);
      final firstShow = show(firstHandle, first);
      await tester.pump();
      final firstPlacement = gateway.shownPlacements['unit-i'];
      gateway.emitInterstitialDisplayed('unit-i', placement: firstPlacement);
      gateway.emitInterstitialHidden('unit-i', placement: firstPlacement);
      expect((await firstShow).shown, isTrue);

      final secondHandle = await loadInterstitial(tester, gateway, platform);
      final secondShow = show(secondHandle, second);
      await tester.pump();
      final secondPlacement = gateway.shownPlacements['unit-i'];
      expect(secondPlacement, isNot(firstPlacement));
      gateway.emitInterstitialDisplayed('unit-i', placement: secondPlacement);
      gateway.emitInterstitialHidden('unit-i', placement: firstPlacement);
      gateway.emitInterstitialRevenue('unit-i');
      gateway.emitInterstitialRevenue('unit-i', placement: firstPlacement);
      gateway.emitInterstitialRevenue(
        'unit-i',
        placement: secondPlacement,
        revenue: 0.007,
      );
      expect(first.whereType<AdPaidCallback>().single.valueMicros, 3000);
      expect(second.whereType<AdClosedCallback>(), isEmpty);
      expect(second.whereType<AdPaidCallback>().single.valueMicros, 7000);
      gateway.emitInterstitialHidden('unit-i', placement: secondPlacement);
      expect((await secondShow).shown, isTrue);
      await tester.pump(const Duration(seconds: 31));
    });

    testWidgets('host can recover after a confirmed dismissal without hidden', (
      tester,
    ) async {
      final gateway = _FakeCloudXGateway();
      final platform = _platform(gateway);
      addTearDown(platform.dispose);
      await platform.init();
      final adapter = _adapter(platform, AdType.interstitial);
      final handle = await loadInterstitial(tester, gateway, platform);
      final events = <AdRawCallback>[];
      final shown = adapter.show(
        placement: const PlacementType('behavior'),
        eventName: 'test',
        ad: handle,
        onCallback: events.add,
      );
      await tester.pump();
      expect(platform.recoverDismissedShow(), isFalse);
      gateway.emitInterstitialDisplayed(
        'unit-i',
        placement: gateway.shownPlacements['unit-i'],
      );
      await tester.pump(const Duration(seconds: 11));
      expect(events.whereType<AdClosedCallback>(), isEmpty);
      expect(platform.recoverDismissedShow(), isTrue);
      expect((await shown).shown, isTrue);
      expect(platform.recoverDismissedShow(), isFalse);
      expect(events.whereType<AdClosedCallback>(), hasLength(1));
      await tester.pump(const Duration(seconds: 31));
    });

    testWidgets('updates handle metadata on expired-ad reload', (tester) async {
      final gateway = _FakeCloudXGateway();
      final platform = _platform(gateway);
      addTearDown(platform.dispose);
      await platform.init();
      final handle = await loadInterstitial(tester, gateway, platform);

      expect(handle.estimatedRevenue, 3000.0);
      gateway.emitInterstitialExpiredReloaded(
        'unit-i',
        network: 'vungle',
        revenue: 0.005,
      );
      expect(handle.loadedNetwork, 'vungle');
      expect(handle.estimatedRevenue, 5000.0);
    });

    testWidgets(
      'second show without callback placement still delivers reward, revenue and hidden',
      (tester) async {
        final gateway = _FakeCloudXGateway();
        final platform = _platform(
          gateway,
          retention: const Duration(seconds: 1),
          watchdog: const Duration(seconds: 3),
        );
        addTearDown(platform.dispose);
        await platform.init();
        final adapter = _adapter(platform, AdType.rewarded);

        Future<CloudXAdHandle> loadRewarded() async {
          final future = adapter.load(
            placement: const PlacementType('level_h'),
            unit: _unit(AdType.rewarded, 'unit-r'),
            timeout: const Duration(seconds: 2),
            eventName: 'test',
          );
          await tester.pump();
          gateway.emitRewardedLoaded('unit-r');
          return (await future).ad! as CloudXAdHandle;
        }

        // First show settles normally (including revenue).
        final firstHandle = await loadRewarded();
        final firstShow = adapter.show(
          placement: const PlacementType('level_h'),
          eventName: 'show_1',
          ad: firstHandle,
        );
        await tester.pump();
        final firstPlacement = gateway.shownPlacements['unit-r'];
        gateway.emitRewardedDisplayed('unit-r', placement: firstPlacement);
        gateway.emitRewardedRevenue('unit-r', placement: firstPlacement);
        gateway.emitRewardedHidden('unit-r', placement: firstPlacement);
        expect((await firstShow).shown, isTrue);

        // Second show receives callbacks with null placement (omitted by SDK/adapter).
        final secondHandle = await loadRewarded();
        final secondCallbacks = <AdRawCallback>[];
        final secondShow = adapter.show(
          placement: const PlacementType('level_h'),
          eventName: 'show_2',
          ad: secondHandle,
          onCallback: secondCallbacks.add,
        );
        await tester.pump();
        gateway.emitRewardedDisplayed('unit-r');
        gateway.emitRewardedReward('unit-r', amount: 25, label: 'gems');
        gateway.emitRewardedRevenue('unit-r', revenue: 0.006);
        gateway.emitRewardedHidden('unit-r');

        expect((await secondShow).shown, isTrue);
        expect(secondCallbacks.whereType<AdShowedCallback>(), hasLength(1));
        final reward = secondCallbacks.whereType<AdRewardedCallback>().single;
        expect(reward.amount, 25);
        expect(reward.label, 'gems');
        expect(
          secondCallbacks.whereType<AdPaidCallback>().single.valueMicros,
          6000.0,
        );
        expect(secondCallbacks.whereType<AdClosedCallback>(), hasLength(1));
        await tester.pump(const Duration(seconds: 2));
      },
    );
  });

  group('CloudX AdPlugin integration', () {
    testWidgets('reports load, show, revenue and close through AdPlugin', (
      tester,
    ) async {
      final gateway = _FakeCloudXGateway();
      final platform = _platform(gateway);
      addTearDown(platform.dispose);
      final events = <AdEvent>[];

      final plugin = AdPlugin(
        config: {
          'ad_cd': 0,
          'load_timeout': 2,
          'common_placements': ['behavior'],
          'behavior': [
            {
              'source': 'cloudx',
              'weight': 1,
              'type': 'interstitial',
              'ad_id': 'unit-i',
            },
          ],
        },
        platforms: [platform],
        onEvent: events.add,
      );
      addTearDown(plugin.dispose);
      await plugin.init();
      expect(plugin.initializationStatus(AdSource.cloudx)?.isSuccess, isTrue);

      final preload = plugin.preload('behavior', eventName: 'test');
      await tester.pump();
      gateway.emitInterstitialLoaded('unit-i');
      expect(await preload, isTrue);

      final showFuture = plugin.show('behavior', eventName: 'test');
      await tester.pump();
      expect(gateway.shownPlacements['unit-i'], startsWith('behavior:'));

      gateway.emitInterstitialDisplayed(
        'unit-i',
        placement: gateway.shownPlacements['unit-i'],
      );
      gateway.emitInterstitialRevenue(
        'unit-i',
        revenue: 0.003,
        placement: gateway.shownPlacements['unit-i'],
      );
      expect(platform.recoverDismissedShow(), isTrue);
      gateway.emitInterstitialHidden(
        'unit-i',
        placement: gateway.shownPlacements['unit-i'],
      );

      final result = await showFuture;
      expect(result.shown, isTrue);

      final loaded = events
          .where((event) => event.eventType == AdEventType.loadSucceeded)
          .single;
      expect(loaded.sourceName, 'cloudx');
      expect(loaded.estimatedRevenue, 3000.0);

      final income = events
          .where((event) => event.eventType == AdEventType.income)
          .single;
      expect(income.revenue, 3000.0);
      expect(income.currency, 'USD');
      expect(
        events.where((event) => event.eventType == AdEventType.close),
        hasLength(1),
      );

      await plugin.dispose();
      expect(gateway.interstitialListener, isNull);
      expect(gateway.rewardedListener, isNull);
    });
  });

  group('CloudX hub disposal', () {
    testWidgets('fails pending loads and releases handles on dispose', (
      tester,
    ) async {
      final gateway = _FakeCloudXGateway();
      final platform = _platform(gateway);
      await platform.init();
      final adapter = _adapter(platform, AdType.interstitial);

      final loadFuture = adapter.load(
        placement: const PlacementType('behavior'),
        unit: _unit(AdType.interstitial, 'unit-i'),
        timeout: const Duration(seconds: 5),
        eventName: 'test',
      );
      await tester.pump();
      platform.dispose();
      final result = await loadFuture;
      expect(result.isSuccess, isFalse);
      expect(gateway.interstitialListener, isNull);
      expect(gateway.rewardedListener, isNull);
    });
  });
}
