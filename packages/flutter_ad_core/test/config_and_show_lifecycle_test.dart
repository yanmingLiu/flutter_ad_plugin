import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_ad_core/flutter_ad_core.dart';
// ignore: implementation_imports
import 'package:flutter_ad_core/src/engine/ad_display_guard.dart';
import 'package:flutter_test/flutter_test.dart';

class _Request {
  _Request(this.id, this.lateAd);
  final String id;
  final void Function(Object, AdType, String)? lateAd;
  final result = Completer<AdLoadResult<Object>>();
  final ad = Object();
  void succeed() => result.complete(
    AdLoadResult.success(ad: ad, type: AdType.interstitial, adUnitId: id),
  );
  void fail() => result.complete(
    AdLoadResult.failure(
      type: AdType.interstitial,
      adUnitId: id,
      error: 'no_fill',
    ),
  );
}

class _Platform extends AdPlatform implements FullscreenAdAdapter {
  @override
  final AdSource source;

  _Platform({this.source = AdSource.pangle, this.initGate});

  final Future<void>? initGate;
  @override
  AdType get type => AdType.interstitial;
  @override
  List<FullscreenAdAdapter> get fullscreenAdapters => [this];
  @override
  List<InlineAdAdapter> get inlineAdapters => [];
  @override
  Future<void> init() async => initGate;
  final loads = <_Request>[];
  final disposed = <Object>[];
  final shown = <Object>[];
  final presentations = <Completer<AdShowResult>>[];
  final callbacks = <void Function(AdRawCallback)?>[];

  @override
  Future<AdLoadResult<Object>> load({
    required PlacementType placement,
    required AdUnitConfig unit,
    required Duration timeout,
    required String eventName,
    bool renderAsFullscreen = false,
    CancellationToken? cancellationToken,
    void Function(AdRawCallback)? onCallback,
    void Function(Object, AdType, String)? onLateAdLoaded,
  }) {
    final request = _Request(unit.id, onLateAdLoaded);
    loads.add(request);
    return request.result.future;
  }

  @override
  Future<AdShowResult> show({
    required PlacementType placement,
    BuildContext? context,
    required String eventName,
    required Object ad,
    VoidCallback? onAdShowed,
    VoidCallback? onClosed,
    int closePassThroughPercent = 0,
    void Function(AdRawCallback)? onCallback,
  }) {
    shown.add(ad);
    callbacks.add(onCallback);
    final result = Completer<AdShowResult>();
    presentations.add(result);
    return result.future;
  }

  @override
  void dispose([Object? ad]) {
    if (ad != null) disposed.add(ad);
  }
}

Map<String, dynamic> config(String id, {int cooldown = 0}) => {
  'ad_cd': cooldown,
  for (final pool in ['behavior', 'behavior2'])
    pool: [
      {
        'source': 'pangle',
        'type': 'interstitial',
        'ad_id': '${id}_$pool',
        'weight': 1,
      },
    ],
};

Future<void> tick() => Future<void>.delayed(Duration.zero);

void main() {
  late _Platform platform;
  late AdPlugin plugin;
  final events = <AdEvent>[];
  setUp(() async {
    events.clear();
    platform = _Platform();
    plugin = AdPlugin(
      config: config('A'),
      platforms: [platform],
      onEvent: events.add,
    );
    await plugin.init();
  });
  tearDown(() => plugin.dispose());

  test(
    'open loads and displays from a ready SDK while another initializes',
    () async {
      final gate = Completer<void>();
      final slow = _Platform(source: AdSource.admob, initGate: gate.future);
      final ready = _Platform();
      final ads = AdPlugin(
        config: {
          'open': [
            {
              'source': 'admob',
              'type': 'interstitial',
              'ad_id': 'slow',
              'weight': 100,
            },
            {
              'source': 'pangle',
              'type': 'interstitial',
              'ad_id': 'ready',
              'weight': 1,
            },
          ],
        },
        platforms: [slow, ready],
      );
      final init = ads.init();
      try {
        final preload = ads.preloadOpen(
          eventName: 'cold_open',
          timeout: const Duration(seconds: 1),
        );
        await tick();
        expect(ads.isInitialized, isFalse);
        expect(slow.loads, isEmpty);
        ready.loads.single.succeed();
        expect(await preload, isTrue);
        final show = ads.showCachedOpen(eventName: 'cold_open');
        await tick();
        expect(ready.shown, [ready.loads.single.ad]);
        ready.presentations.single.complete(
          AdShowResult.failure(
            requestedPlacement: PlacementType('open'),
            errorReason: 'test_complete',
          ),
        );
        await show;
      } finally {
        gate.complete();
        await init;
        await ads.dispose();
      }
    },
  );

  test(
    'open timeout prevents requesting an SDK that becomes ready later',
    () async {
      final gate = Completer<void>();
      final slow = _Platform(initGate: gate.future);
      final ads = AdPlugin(
        config: {
          'open': [
            {
              'source': 'pangle',
              'type': 'interstitial',
              'ad_id': 'slow',
              'weight': 1,
            },
          ],
        },
        platforms: [slow],
      );
      final init = ads.init();
      expect(
        await ads.preloadOpen(
          eventName: 'cold_open',
          timeout: const Duration(milliseconds: 10),
        ),
        isFalse,
      );
      gate.complete();
      await init;
      await tick();
      expect(slow.loads, isEmpty);
      await ads.dispose();
    },
  );

  for (final success in [true, false]) {
    test(
      'old load (success=$success) cannot replace new inventory or pending load',
      () async {
        final old = plugin.preload('behavior', eventName: 'old');
        await tick();
        final a = platform.loads.single;
        await plugin.updateConfig(config('B'));
        final fresh = plugin.preload('behavior', eventName: 'fresh');
        await tick();
        final b = platform.loads.last;
        expect(b.id, 'B_behavior');
        if (success) {
          a.succeed();
        } else {
          a.fail();
        }
        expect(await old, isFalse);
        final lateAd = Object();
        a.lateAd!(lateAd, AdType.interstitial, a.id);
        expect(platform.disposed, [if (success) a.ad, lateAd]);
        final duplicate = plugin.preload('behavior', eventName: 'duplicate');
        await tick();
        expect(platform.loads.length, 2);
        b.succeed();
        expect(await fresh, isTrue);
        expect(await duplicate, isTrue);
        final show = plugin.show('behavior', eventName: 'scene');
        await tick();
        expect(platform.shown.single, same(b.ad));
        platform.presentations.single.complete(AdShowResult.success());
        expect((await show).shown, isTrue);
      },
    );
  }

  test(
    'concurrent show, config update during display and thrown SDK error',
    () async {
      final load = plugin.preload('behavior', eventName: 'load');
      await tick();
      final a = platform.loads.single;
      a.succeed();
      await load;
      final first = plugin.show('behavior', eventName: 'first');
      final concurrent = plugin.show('behavior', eventName: 'other');
      expect((await concurrent).shown, isFalse);
      expect(platform.presentations.length, 1);
      await plugin.updateConfig(config('B'));
      expect(platform.disposed, isEmpty);
      platform.callbacks.single!(AdRewardedCallback(a.ad, 1, null, null));
      expect(events.last.eventName, 'first');
      expect(events.last.eventType, AdEventType.reward);
      platform.presentations.single.completeError(StateError('show failed'));
      expect((await first).errorReason, 'show_failed');
      expect(platform.disposed, [a.ad]);
      final nextLoad = plugin.preload('behavior', eventName: 'reload');
      await tick();
      platform.loads.last.succeed();
      await nextLoad;
      final next = plugin.show('behavior', eventName: 'retry');
      await tick();
      expect(platform.shown.length, 2);
      platform.presentations.last.complete(AdShowResult.success());
      expect((await next).shown, isTrue);
    },
  );

  test(
    'sequence owns both rounds and retains first round cooldown on second failure',
    () async {
      await plugin.updateConfig({
        ...config('A', cooldown: 30),
        'common_placements': ['behavior', 'behavior', 'behavior2'],
      });
      final loads = plugin.preloadPlacements([
        'behavior',
        'behavior2',
      ], eventName: 'load');
      await tick();
      expect(platform.loads.length, 2);
      for (final request in platform.loads) {
        request.succeed();
      }
      await loads;
      final sequence = plugin.showSequence('behavior', eventName: 'sequence');
      await tick();
      platform.presentations.first.complete(AdShowResult.success());
      final competing = plugin.show('behavior2', eventName: 'competing');
      expect((await competing).errorReason, contains('fullscreenShowing'));
      expect(platform.shown.length, 2);
      platform.presentations.last.completeError(StateError('second failed'));
      expect((await sequence).results.map((r) => r.shown), [true, false]);
      expect(
        (await plugin.show('behavior', eventName: 'cooldown')).errorReason,
        'in_cd',
      );
    },
  );

  test(
    'non-throwing failure returns report showFail and dispose the ad once',
    () async {
      final load = plugin.preload('behavior', eventName: 'load');
      await tick();
      final req = platform.loads.single;
      req.succeed();
      await load;

      final show = plugin.show('behavior', eventName: 'fail_return');
      await tick();
      platform.presentations.single.complete(
        AdShowResult.failure(errorReason: 'adapter_busy'),
      );
      final result = await show;
      expect(result.shown, isFalse);
      expect(result.errorReason, 'adapter_busy');
      expect(platform.disposed, [req.ad]);
      final showFail = events
          .where((e) => e.eventType == AdEventType.showFail)
          .single;
      expect(showFail.errorReason, 'adapter_busy');
    },
  );

  test('AdDisplayGuard resets cooldown when system clock moves backwards', () {
    var clock = DateTime(2026, 6, 1, 12, 0, 0);
    final guard = AdDisplayGuard(now: () => clock);
    final adConfig = AdConfigParser().parse(config('A', cooldown: 30));
    const behavior = PlacementType('behavior');
    const behavior2 = PlacementType('behavior2');

    guard.markShowCompleted(behavior);
    clock = clock.add(const Duration(seconds: 10));
    expect(
      guard.tryAcquire(behavior, adConfig, Object()).reason,
      AdGuardBlockReason.samePlacementCooldown,
    );
    expect(
      guard.tryAcquire(behavior2, adConfig, Object()).reason,
      AdGuardBlockReason.differentPlacementCooldown,
    );

    // Move system clock backwards by 1 hour.
    clock = clock.subtract(const Duration(hours: 1));
    final session1 = Object();
    expect(guard.tryAcquire(behavior, adConfig, session1).allowed, isTrue);
    guard.release(session1);

    final session2 = Object();
    expect(guard.tryAcquire(behavior2, adConfig, session2).allowed, isTrue);
    guard.release(session2);
  });
}
