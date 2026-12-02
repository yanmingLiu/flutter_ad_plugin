import 'package:applovin_max/applovin_max.dart';
import 'package:flutter/services.dart';
import 'package:flutter_ad_max/flutter_ad_max.dart';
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
}
