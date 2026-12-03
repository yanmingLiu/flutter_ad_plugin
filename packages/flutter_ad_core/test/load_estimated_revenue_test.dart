import 'package:flutter/widgets.dart';
import 'package:flutter_ad_core/flutter_ad_core.dart';
// ignore: implementation_imports
import 'package:flutter_ad_core/src/engine/ad_cache_service.dart';
// ignore: implementation_imports
import 'package:flutter_ad_core/src/engine/ad_event_mapper.dart';
// ignore: implementation_imports
import 'package:flutter_ad_core/src/engine/ad_loader_service.dart';
import 'package:flutter_test/flutter_test.dart';

const _placement = PlacementType('interstitial');

class _RecordingReporter implements AdEventReporter {
  final List<AdEvent> events = [];

  @override
  Future<void> report(AdEvent event) async {
    events.add(event);
  }
}

class _Config implements AdConfigRepository {
  _Config(this.config);

  final AdConfig config;

  @override
  Future<AdConfig> getConfig() async => config;
}

class _StubFullscreenAdapter implements FullscreenAdAdapter {
  _StubFullscreenAdapter({
    required this.source,
    required this.type,
    required this.onLoad,
  });

  @override
  final AdSource source;

  @override
  final AdType type;

  final Future<AdLoadResult<Object>> Function(AdUnitConfig unit) onLoad;
  final List<String> loadedUnitIds = [];

  @override
  Future<AdLoadResult<Object>> load({
    required PlacementType placement,
    required AdUnitConfig unit,
    required Duration timeout,
    required String eventName,
    bool renderAsFullscreen = false,
    CancellationToken? cancellationToken,
    void Function(AdRawCallback callback)? onCallback,
    void Function(Object ad, AdType type, String adUnitId)? onLateAdLoaded,
  }) {
    loadedUnitIds.add(unit.id);
    return onLoad(unit);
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
    void Function(AdRawCallback callback)? onCallback,
  }) async {
    return AdShowResult.success();
  }

  @override
  void dispose(Object ad) {}
}

void main() {
  test('AdSource.pangle exposes expected identifier and equality', () {
    expect(AdSource.pangle.name, 'pangle');
    expect(AdSource.pangle, const AdSource('pangle'));
    expect(AdSource.pangle.toString(), 'pangle');
  });

  test('AdSource.cloudx exposes expected identifier and equality', () {
    expect(AdSource.cloudx.name, 'cloudx');
    expect(AdSource.cloudx, const AdSource('cloudx'));
    expect(AdSource.cloudx.toString(), 'cloudx');
  });

  test(
    'AdLoadResult defaults estimatedRevenue to null on success and failure',
    () {
      const legacySuccess = AdLoadResult.success(
        ad: 'ad',
        type: AdType.interstitial,
        adUnitId: 'unit_legacy',
        network: 'AdMob',
      );
      expect(legacySuccess.estimatedRevenue, isNull);

      const failure = AdLoadResult<Object>.failure(
        type: AdType.interstitial,
        adUnitId: 'unit_fail',
        error: 'failed',
      );
      expect(failure.estimatedRevenue, isNull);
    },
  );

  test(
    'AdLoaderService forwards AdLoadResult.estimatedRevenue to loadSucceeded event',
    () async {
      for (final expectedRevenue in [3000.0, 0.0, null]) {
        final reporter = _RecordingReporter();
        final cache = AdCacheService();
        final adapter = _StubFullscreenAdapter(
          source: AdSource.pangle,
          type: AdType.interstitial,
          onLoad: (unit) async {
            if (unit.id == 'high_weight_fail') {
              return AdLoadResult.failure(
                type: AdType.interstitial,
                adUnitId: unit.id,
                error: 'no_fill',
              );
            }
            return AdLoadResult.success(
              ad: Object(),
              type: AdType.interstitial,
              adUnitId: unit.id,
              network: 'Mintegral',
              estimatedRevenue: expectedRevenue,
            );
          },
        );
        final loader = AdLoaderService(
          configRepository: _Config(
            AdConfig(
              loadTimeoutSeconds: 5,
              adCdSeconds: 0,
              placements: {
                _placement: const [
                  AdUnitConfig(
                    source: AdSource.pangle,
                    weight: 1,
                    type: AdType.interstitial,
                    id: 'low_weight_ok',
                  ),
                  AdUnitConfig(
                    source: AdSource.pangle,
                    weight: 10,
                    type: AdType.interstitial,
                    id: 'high_weight_fail',
                  ),
                ],
              },
            ),
          ),
          adapterRegistry: AdAdapterRegistry(fullscreenAdapters: [adapter]),
          cache: cache,
          eventMapper: AdEventMapper(),
          reporter: reporter,
        );
        addTearDown(loader.dispose);

        final loaded = await loader.preloadPlacement(
          _placement,
          eventName: 'test_load',
        );

        expect(loaded, isTrue);
        expect(adapter.loadedUnitIds, ['high_weight_fail', 'low_weight_ok']);

        final loadRequested = reporter.events
            .where((e) => e.eventType == AdEventType.loadRequested)
            .toList();
        expect(loadRequested.every((e) => e.estimatedRevenue == null), isTrue);

        final loadSucceeded = reporter.events
            .where((e) => e.eventType == AdEventType.loadSucceeded)
            .single;
        expect(loadSucceeded.source, AdSource.pangle);
        expect(loadSucceeded.network, 'Mintegral');
        expect(loadSucceeded.estimatedRevenue, expectedRevenue);
        expect(loadSucceeded.toJson()['estimated_revenue'], expectedRevenue);
      }
    },
  );
}
