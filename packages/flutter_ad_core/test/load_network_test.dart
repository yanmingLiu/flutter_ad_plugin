import 'dart:async';

import 'package:flutter_ad_core/flutter_ad_core.dart';
import 'package:flutter_test/flutter_test.dart';

class _Loader with CommonLoaderMixin<String> {}

void main() {
  test(
    'successful SDK load preserves its network; absent metadata stays null',
    () async {
      for (final network in ['SDK network', null]) {
        final result = await _Loader().loadWithCompleter(
          unit: const AdUnitConfig(
            source: AdSource('test'),
            weight: 1,
            type: AdType.interstitial,
            id: 'unit',
          ),
          timeout: const Duration(seconds: 1),
          loadTimeoutLabel: 'test',
          sourceName: 'test',
          typeName: 'interstitial',
          networkOf: (_) => network,
          startLoad: (loaded, failed) async => loaded('ad'),
        );
        expect(result.isSuccess, isTrue);
        expect(result.network, network);
      }
    },
  );

  test(
    'CommonLoaderMixin forwards estimatedRevenueOf to AdLoadResult.success',
    () async {
      final result = await _Loader().loadWithCompleter(
        unit: const AdUnitConfig(
          source: AdSource('test'),
          weight: 1,
          type: AdType.interstitial,
          id: 'unit',
        ),
        timeout: const Duration(seconds: 1),
        loadTimeoutLabel: 'test',
        sourceName: 'test',
        typeName: 'interstitial',
        networkOf: (_) => 'Pangle',
        estimatedRevenueOf: (_) => 4200.0,
        startLoad: (loaded, failed) async => loaded('ad'),
      );
      expect(result.isSuccess, isTrue);
      expect(result.network, 'Pangle');
      expect(result.estimatedRevenue, 4200.0);
    },
  );

  test(
    'CommonLoaderMixin times out even when startLoad future stays pending',
    () async {
      final neverFinishes = Completer<void>();
      late void Function(String ad) triggerLoaded;
      final lateAds = <String>[];

      final result = await _Loader().loadWithCompleter(
        unit: const AdUnitConfig(
          source: AdSource('test'),
          weight: 1,
          type: AdType.banner,
          id: 'hung-banner',
        ),
        timeout: const Duration(milliseconds: 25),
        loadTimeoutLabel: 'banner',
        sourceName: 'test',
        typeName: 'banner',
        onLateAdLoaded: lateAds.add,
        startLoad: (loaded, failed) {
          triggerLoaded = loaded;
          return neverFinishes.future;
        },
      );

      expect(result.isSuccess, isFalse);
      expect(result.error, isA<TimeoutException>());

      // 超时后若底层回调迟到或启动异步抛错，应正常交由 onLateAdLoaded 并安全收尾。
      triggerLoaded('late-ad');
      expect(lateAds, ['late-ad']);

      neverFinishes.completeError(StateError('late start failure'));
      await Future<void>.delayed(Duration.zero);
    },
  );
}
