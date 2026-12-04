import 'dart:async';

import 'package:flutter_ad_core/flutter_ad_core.dart';
import 'package:flutter_test/flutter_test.dart';

class _Platform extends AdPlatform {
  _Platform(this.source, this.initialize, {this.onDispose});
  @override
  final AdSource source;
  final Future<void> Function() initialize;
  final void Function()? onDispose;
  int disposeCalls = 0;
  @override
  Future<void> init() => initialize();
  @override
  List<FullscreenAdAdapter> get fullscreenAdapters => [];
  @override
  List<InlineAdAdapter> get inlineAdapters => [];
  @override
  void dispose() {
    disposeCalls++;
    onDispose?.call();
  }
}

void main() {
  test(
    'reports pending and successful initialization with immutable snapshots',
    () async {
      final gate = Completer<void>();
      final ads = AdPlugin(
        config: {},
        platforms: [_Platform(AdSource.admob, () => gate.future)],
      );
      expect(
        ads.initializationStatus(AdSource.admob)?.state,
        AdInitializationState.notStarted,
      );
      expect(ads.initializationStatus(AdSource.max), isNull);
      expect(ads.initializationStatus(null), isNull);
      final before = ads.initializationStatuses;
      final pending = ads.init();
      expect(
        ads.initializationStatus(AdSource.admob)?.state,
        AdInitializationState.initializing,
      );
      gate.complete();
      await pending;
      expect(ads.initializationStatus(AdSource.admob)?.isSuccess, isTrue);
      expect(before[AdSource.admob]?.state, AdInitializationState.notStarted);
      expect(() => before.clear(), throwsUnsupportedError);
      await ads.dispose();
    },
  );

  test(
    'preserves failure details, other platform results and retry results',
    () async {
      var fail = true;
      final error = StateError('SDK failure');
      final ads = AdPlugin(
        config: {},
        platforms: [
          _Platform(AdSource.admob, () async {}),
          _Platform(AdSource.topon, () async {
            if (fail) throw error;
          }),
          _Platform(AdSource.max, () async {}),
        ],
      );
      await expectLater(ads.init(), throwsA(same(error)));
      expect(ads.isInitialized, isFalse);
      expect(ads.initializationStatus(AdSource.admob)?.isSuccess, isTrue);
      expect(
        ads.initializationStatus(AdSource.topon)?.state,
        AdInitializationState.failed,
      );
      expect(ads.initializationStatus(AdSource.topon)?.error, same(error));
      expect(ads.initializationStatus(AdSource.max)?.isSuccess, isTrue);
      fail = false;
      await ads.init();
      expect(
        ads.initializationStatuses.values.every((status) => status.isSuccess),
        isTrue,
      );
      expect(ads.initializationStatus(AdSource.topon)?.error, isNull);
      await ads.dispose();
    },
  );

  test('dispose releases platforms after initialization has failed', () async {
    final first = _Platform(AdSource.admob, () async {});
    final second = _Platform(AdSource.topon, () async {
      throw StateError('SDK failure');
    });
    final ads = AdPlugin(config: {}, platforms: [first, second]);

    await expectLater(ads.init(), throwsStateError);
    expect([first.disposeCalls, second.disposeCalls], [0, 0]);

    await ads.dispose();
    await ads.dispose();
    expect([first.disposeCalls, second.disposeCalls], [1, 1]);
  });

  test(
    'init failure does not dispose platforms so retry succeeds; dispose waits for in-flight initialization',
    () async {
      var failSecond = true;
      var firstDisposed = false;
      final first = _Platform(AdSource.admob, () async {
        if (firstDisposed) {
          throw StateError('platform disposed before retry');
        }
      }, onDispose: () => firstDisposed = true);
      final second = _Platform(AdSource.topon, () async {
        if (failSecond) throw StateError('transient failure');
      });
      final ads = AdPlugin(config: {}, platforms: [first, second]);

      await expectLater(ads.init(), throwsStateError);
      expect(first.disposeCalls, 0);
      expect(second.disposeCalls, 0);

      failSecond = false;
      await ads.init();
      expect(ads.isInitialized, isTrue);
      expect(first.disposeCalls, 0);

      await ads.dispose();
      expect(first.disposeCalls, 1);
      expect(second.disposeCalls, 1);

      final gate = Completer<void>();
      var trailingInitCalls = 0;
      final slow = _Platform(AdSource.admob, () => gate.future);
      final trailing = _Platform(AdSource.max, () async {
        trailingInitCalls++;
      });
      final configStarted = Completer<void>();
      final cancelledAds = AdPlugin(
        config: {},
        platforms: [slow, trailing],
        configLoader: () async {
          configStarted.complete();
          return {};
        },
      );
      final pendingInit = cancelledAds.init();
      expect(trailingInitCalls, 1);
      expect(configStarted.isCompleted, isTrue);
      expect(cancelledAds.isInitialized, isFalse);
      final pendingDispose = cancelledAds.dispose();
      gate.complete();
      await pendingInit;
      await pendingDispose;
      expect(trailingInitCalls, 1);
      expect(slow.disposeCalls, 1);
      expect(trailing.disposeCalls, 1);
    },
  );
}
