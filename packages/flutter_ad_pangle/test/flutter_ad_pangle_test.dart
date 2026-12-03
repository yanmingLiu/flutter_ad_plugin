import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_ad_pangle/flutter_ad_pangle.dart';
// ignore: implementation_imports
import 'package:flutter_ad_pangle/src/ad_callbacks.dart';
// ignore: implementation_imports
import 'package:flutter_ad_pangle/src/ad_metadata.dart';
// ignore: implementation_imports
import 'package:flutter_ad_pangle/src/configuration.dart';
import 'package:flutter_test/flutter_test.dart';

class _MethodCallRecord {
  const _MethodCallRecord(this.method, this.arguments);

  final String method;
  final Object? arguments;
}

class _PangleTestHarness {
  _PangleTestHarness(this.binding) {
    messenger.setMockMethodCallHandler(methodChannel, (call) async {
      calls.add(_MethodCallRecord(call.method, call.arguments));
      final handler = methodHandlers[call.method];
      if (handler != null) {
        return handler(call);
      }
      return switch (call.method) {
        'initialize' => <String, Object?>{
          'sdkVersion': '8.5.6.2',
          'mediationVersion': '8.5.6.2',
          'isMediationWorkable': true,
        },
        'isReady' => true,
        'showAd' => true,
        'disposeAd' => null,
        'disposeAll' => null,
        'showDebugger' => <String, Object?>{
          'supported': false,
          'message': 'PAGMVisualDebug not linked',
        },
        _ => null,
      };
    });

    messenger.setMockStreamHandler(
      eventChannel,
      MockStreamHandler.inline(
        onListen: (arguments, events) {
          eventSink = events;
        },
        onCancel: (arguments) {
          eventSink = null;
        },
      ),
    );
  }

  final TestWidgetsFlutterBinding binding;
  TestDefaultBinaryMessenger get messenger => binding.defaultBinaryMessenger;

  static const MethodChannel methodChannel = MethodChannel(
    pangleMethodChannelName,
  );
  static const EventChannel eventChannel = EventChannel(pangleEventChannelName);

  final List<_MethodCallRecord> calls = [];
  final Map<String, Future<Object?> Function(MethodCall call)> methodHandlers =
      {};
  MockStreamHandlerEventSink? eventSink;

  Future<void> emitEvent(Map<String, Object?> payload) async {
    final sink = eventSink;
    if (sink == null) {
      throw StateError('EventChannel listener is not attached');
    }
    sink.success(payload);
    await Future<void>.delayed(Duration.zero);
  }

  void emitEventSync(Map<String, Object?> payload) {
    final sink = eventSink;
    if (sink == null) {
      throw StateError('EventChannel listener is not attached');
    }
    sink.success(payload);
  }

  void dispose() {
    messenger.setMockMethodCallHandler(methodChannel, null);
    messenger.setMockStreamHandler(eventChannel, null);
  }
}

AdUnitConfig _unit(AdType type, String id) =>
    AdUnitConfig(source: AdSource.pangle, weight: 1, type: type, id: id);

void main() {
  final binding = TestWidgetsFlutterBinding.ensureInitialized();

  group('PanglePlatform lifecycle & configuration', () {
    test(
      'enforces single-live-instance guard and allows recreate after dispose',
      () {
        final harness = _PangleTestHarness(binding);
        addTearDown(harness.dispose);

        expect(() => PanglePlatform(appId: '  '), throwsArgumentError);
        expect(
          () => PanglePlatform(
            appId: 'app-1',
            lateRevenueRetention: const Duration(seconds: -1),
          ),
          throwsArgumentError,
        );

        final first = PanglePlatform(appId: 'app-1');
        expect(() => PanglePlatform(appId: 'app-2'), throwsStateError);

        first.dispose();
        expect(
          harness.calls.where((c) => c.method == 'disposeAll'),
          hasLength(1),
        );
        expect(harness.calls.last.arguments, const <String, Object?>{});

        final second = PanglePlatform(appId: 'app-2');
        addTearDown(second.dispose);
        expect(second.source, AdSource.pangle);
        expect(second.inlineAdapters, isEmpty);
        expect(second.fullscreenAdapters.map((a) => a.type), [
          AdType.open,
          AdType.interstitial,
          AdType.rewarded,
        ]);
        expect(second.bannerWidget(Object()), isNull);
        expect(second.nativeWidget(Object()), isNull);
      },
    );

    test('passes privacy only when set and supports retryable init', () async {
      final harness = _PangleTestHarness(binding);
      addTearDown(harness.dispose);

      var attempts = 0;
      harness.methodHandlers['initialize'] = (call) async {
        attempts++;
        if (attempts == 1) {
          throw PlatformException(
            code: 'INIT_FAILED',
            message: 'network unavailable',
          );
        }
        return <String, Object?>{
          'sdkVersion': '8.5.6.0',
          'mediationVersion': '8.5.6.0',
          'isMediationWorkable': true,
        };
      };

      final platform = PanglePlatform(
        appId: 'pangle-app',
        logEnabled: true,
        privacy: const PanglePrivacyConfig(gdprConsent: 1, doNotSell: 0),
      );
      addTearDown(platform.dispose);

      expect(
        platform.initializationStatus.state,
        AdInitializationState.notStarted,
      );

      await expectLater(platform.init(), throwsA(isA<PlatformException>()));
      expect(platform.initializationStatus.state, AdInitializationState.failed);
      expect(platform.initializationStatus.error, isA<PlatformException>());

      await platform.init();
      expect(
        platform.initializationStatus.state,
        AdInitializationState.succeeded,
      );
      expect(platform.initializationInfo?.sdkVersion, '8.5.6.0');
      expect(platform.initializationInfo?.mediationVersion, '8.5.6.0');
      expect(platform.initializationInfo?.isMediationWorkable, isTrue);

      final initCalls = harness.calls
          .where((c) => c.method == 'initialize')
          .toList();
      expect(initCalls, hasLength(2));
      expect(initCalls.first.arguments, {
        'appId': 'pangle-app',
        'logEnabled': true,
        'privacy': {'gdprConsent': 1, 'doNotSell': 0},
      });
    });

    test('leaves privacy null when omitted or all fields null', () async {
      final harness = _PangleTestHarness(binding);
      addTearDown(harness.dispose);

      final platform = PanglePlatform(
        appId: 'pangle-app',
        privacy: const PanglePrivacyConfig(),
      );
      addTearDown(platform.dispose);

      await platform.init();
      final initCall = harness.calls.singleWhere(
        (c) => c.method == 'initialize',
      );
      expect(initCall.arguments, {
        'appId': 'pangle-app',
        'logEnabled': false,
        'privacy': null,
      });

      final debugger = await platform.showDebugger();
      expect(debugger.supported, isFalse);
      expect(debugger.message, 'PAGMVisualDebug not linked');
    });

    test('dispose resets initialization state and clears handles', () async {
      final harness = _PangleTestHarness(binding);
      addTearDown(harness.dispose);

      final platform = PanglePlatform(appId: 'pangle-app');
      await platform.init();
      expect(platform.initializationStatus.isSuccess, isTrue);

      platform.dispose();
      expect(
        platform.initializationStatus.state,
        AdInitializationState.notStarted,
      );
      expect(platform.initializationInfo, isNull);
      await expectLater(platform.init(), throwsStateError);
    });
  });

  group('Revenue parsing & paid validation', () {
    test(
      'converts num and String revenues once and rejects invalid inputs',
      () {
        expect(parsePangleRevenueMicros(0.003), 3000.0);
        expect(parsePangleRevenueMicros('0.003'), 3000.0);
        expect(parsePangleRevenueMicros(' 0.0025 '), 2500.0);
        expect(parsePangleRevenueMicros(0), 0.0);
        expect(parsePangleRevenueMicros(0.0), 0.0);
        expect(parsePangleRevenueMicros('0'), 0.0);
        expect(parsePangleRevenueMicros('0.0'), 0.0);
        expect(parsePangleRevenueMicros(-0.0), 0.0);

        expect(parsePangleRevenueMicros(null), isNull);
        expect(parsePangleRevenueMicros(''), isNull);
        expect(parsePangleRevenueMicros('   '), isNull);
        expect(parsePangleRevenueMicros(-0.001), isNull);
        expect(parsePangleRevenueMicros('-1'), isNull);
        expect(parsePangleRevenueMicros(double.nan), isNull);
        expect(parsePangleRevenueMicros('NaN'), isNull);
        expect(parsePangleRevenueMicros(double.infinity), isNull);
        expect(parsePangleRevenueMicros('Infinity'), isNull);
        expect(parsePangleRevenueMicros(double.negativeInfinity), isNull);
        expect(parsePangleRevenueMicros('-Infinity'), isNull);
        expect(parsePangleRevenueMicros('invalid'), isNull);
      },
    );

    test(
      'paid emits only for revenue >= 0 and non-empty currency with network fallback',
      () async {
        final harness = _PangleTestHarness(binding);
        addTearDown(harness.dispose);

        harness.methodHandlers['loadAd'] = (call) async => <String, Object?>{
          'network': 'Mintegral',
          'revenue': 0.003,
          'currency': 'USD',
        };

        final platform = PanglePlatform(appId: 'app-1');
        addTearDown(platform.dispose);
        await platform.init();

        final adapter = platform.fullscreenAdapters.firstWhere(
          (a) => a.type == AdType.interstitial,
        );
        final loadResult = await adapter.load(
          placement: const PlacementType('inter'),
          unit: _unit(AdType.interstitial, 'slot-1'),
          timeout: const Duration(seconds: 2),
          eventName: 'test',
        );
        expect(loadResult.isSuccess, isTrue);
        expect(loadResult.network, 'Mintegral');
        expect(loadResult.estimatedRevenue, 3000.0);

        final handle = loadResult.ad! as PangleAdHandle;
        final callbacks = <AdRawCallback>[];
        final showFuture = adapter.show(
          placement: const PlacementType('inter'),
          eventName: 'test',
          ad: handle,
          onCallback: callbacks.add,
        );
        await Future<void>.delayed(Duration.zero);

        // Invalid paid events must be ignored (and not lock out valid paid).
        await harness.emitEvent({
          'adHandle': handle.adHandle,
          'event': 'paid',
          'revenue': -0.5,
          'currency': 'USD',
        });
        await harness.emitEvent({
          'adHandle': handle.adHandle,
          'event': 'paid',
          'revenue': 0.003,
          'currency': '   ',
        });
        await harness.emitEvent({
          'adHandle': handle.adHandle,
          'event': 'paid',
          'revenue': double.nan,
          'currency': 'USD',
        });
        expect(callbacks.whereType<AdPaidCallback>(), isEmpty);

        // Valid zero revenue with non-empty currency emits and falls back to load network.
        await harness.emitEvent({
          'adHandle': handle.adHandle,
          'event': 'paid',
          'revenue': 0,
          'currency': 'USD',
        });
        await harness.emitEvent({
          'adHandle': handle.adHandle,
          'event': 'dismissed',
        });
        expect((await showFuture).shown, isTrue);

        final paid = callbacks.whereType<AdPaidCallback>().single;
        expect(paid.valueMicros, 0.0);
        expect(paid.currencyCode, 'USD');
        expect(paid.network, 'Mintegral');
        expect(paid.estimatedRevenue, 3000.0);
      },
    );
  });

  group('Fullscreen lifecycle, dedup, reward & isolation', () {
    test('isolates concurrent loads and shows for the same slotId', () async {
      final harness = _PangleTestHarness(binding);
      addTearDown(harness.dispose);

      final pendingLoads = <String, Completer<Map<String, Object?>>>{};
      harness.methodHandlers['loadAd'] = (call) {
        final args = call.arguments as Map;
        final adHandle = args['adHandle'] as String;
        final completer = Completer<Map<String, Object?>>();
        pendingLoads[adHandle] = completer;
        return completer.future;
      };

      final platform = PanglePlatform(appId: 'app-1');
      addTearDown(platform.dispose);
      await platform.init();

      final adapter = platform.fullscreenAdapters.firstWhere(
        (a) => a.type == AdType.rewarded,
      );
      final unit = _unit(AdType.rewarded, 'same-slot');

      final future1 = adapter.load(
        placement: const PlacementType('reward'),
        unit: unit,
        timeout: const Duration(seconds: 5),
        eventName: 'e1',
      );
      final future2 = adapter.load(
        placement: const PlacementType('reward'),
        unit: unit,
        timeout: const Duration(seconds: 5),
        eventName: 'e2',
      );
      await Future<void>.delayed(Duration.zero);

      expect(pendingLoads.keys, hasLength(2));
      final handleId1 = pendingLoads.keys.elementAt(0);
      final handleId2 = pendingLoads.keys.elementAt(1);
      expect(handleId1, isNot(handleId2));

      // Complete second request first, then first request.
      pendingLoads[handleId2]!.complete({
        'network': 'Unity',
        'revenue': 0.005,
        'currency': 'USD',
      });
      pendingLoads[handleId1]!.complete({
        'network': 'Pangle',
        'revenue': '0.003',
        'currency': 'USD',
      });

      final res1 = await future1;
      final res2 = await future2;
      expect(res1.isSuccess, isTrue);
      expect(res2.isSuccess, isTrue);
      expect(res1.network, 'Pangle');
      expect(res1.estimatedRevenue, 3000.0);
      expect(res2.network, 'Unity');
      expect(res2.estimatedRevenue, 5000.0);

      final h1 = res1.ad! as PangleAdHandle;
      final h2 = res2.ad! as PangleAdHandle;
      final cb1 = <AdRawCallback>[];
      final cb2 = <AdRawCallback>[];

      final show1 = adapter.show(
        placement: const PlacementType('reward'),
        eventName: 's1',
        ad: h1,
        onCallback: cb1.add,
      );
      final show2 = adapter.show(
        placement: const PlacementType('reward'),
        eventName: 's2',
        ad: h2,
        onCallback: cb2.add,
      );
      await Future<void>.delayed(Duration.zero);

      await harness.emitEvent({
        'adHandle': h2.adHandle,
        'event': 'showed',
        'network': 'Unity',
      });
      await harness.emitEvent({'adHandle': h1.adHandle, 'event': 'showed'});
      await harness.emitEvent({
        'adHandle': h2.adHandle,
        'event': 'rewarded',
        'rewardAmount': 10,
        'rewardName': 'coins',
      });
      await harness.emitEvent({'adHandle': h1.adHandle, 'event': 'dismissed'});
      await harness.emitEvent({'adHandle': h2.adHandle, 'event': 'dismissed'});

      expect((await show1).shown, isTrue);
      expect((await show2).shown, isTrue);
      expect(cb1.whereType<AdShowedCallback>().single.network, 'Pangle');
      expect(cb1.whereType<AdRewardedCallback>(), isEmpty);
      expect(cb2.whereType<AdShowedCallback>().single.network, 'Unity');
      expect(cb2.whereType<AdRewardedCallback>().single.amount, 10);
      expect(cb2.whereType<AdRewardedCallback>().single.label, 'coins');
    });

    test(
      'keeps timed-out load running for onLateAdLoaded while hard cancel or missing callback disposes',
      () async {
        final harness = _PangleTestHarness(binding);
        addTearDown(harness.dispose);

        final loadCompleters = <Completer<Map<String, Object?>>>[];
        harness.methodHandlers['loadAd'] = (call) {
          final completer = Completer<Map<String, Object?>>();
          loadCompleters.add(completer);
          return completer.future;
        };

        final platform = PanglePlatform(appId: 'app-1');
        addTearDown(platform.dispose);
        await platform.init();

        final adapter = platform.fullscreenAdapters.firstWhere(
          (a) => a.type == AdType.open,
        );

        // 1. Timeout with onLateAdLoaded: must NOT disposeAd on timeout, caches late ad for next show.
        Object? lateAd;
        AdType? lateType;
        String? lateUnitId;
        final timedOut = await adapter.load(
          placement: const PlacementType('open'),
          unit: _unit(AdType.open, 'open-slot'),
          timeout: const Duration(milliseconds: 20),
          eventName: 'timeout_test',
          onLateAdLoaded: (ad, type, adUnitId) {
            lateAd = ad;
            lateType = type;
            lateUnitId = adUnitId;
          },
        );
        expect(timedOut.isSuccess, isFalse);
        expect(timedOut.error, isA<TimeoutException>());
        expect(harness.calls.where((c) => c.method == 'disposeAd'), isEmpty);

        final timedOutHandle =
            (harness.calls.firstWhere((c) => c.method == 'loadAd').arguments
                    as Map)['adHandle']
                as String;
        loadCompleters.first.complete({
          'network': 'Pangle',
          'revenue': 0.003,
          'currency': 'USD',
        });
        await Future<void>.delayed(Duration.zero);

        expect(
          harness.calls.any(
            (c) =>
                c.method == 'disposeAd' &&
                (c.arguments as Map)['adHandle'] == timedOutHandle,
          ),
          isFalse,
        );
        expect(lateAd, isA<PangleAdHandle>());
        expect(lateType, AdType.open);
        expect(lateUnitId, 'open-slot');

        final lateHandle = lateAd! as PangleAdHandle;
        expect(lateHandle.loadedNetwork, 'Pangle');
        expect(lateHandle.estimatedRevenue, 3000.0);

        final lateShowCallbacks = <AdRawCallback>[];
        final lateShowFuture = adapter.show(
          placement: const PlacementType('open'),
          eventName: 'next_scene_show',
          ad: lateHandle,
          onCallback: lateShowCallbacks.add,
        );
        await Future<void>.delayed(Duration.zero);
        await harness.emitEvent({
          'adHandle': lateHandle.adHandle,
          'event': 'showed',
        });
        await harness.emitEvent({
          'adHandle': lateHandle.adHandle,
          'event': 'paid',
          'revenue': 0.003,
          'currency': 'USD',
        });
        await harness.emitEvent({
          'adHandle': lateHandle.adHandle,
          'event': 'dismissed',
        });
        expect((await lateShowFuture).shown, isTrue);
        expect(
          lateShowCallbacks.whereType<AdShowedCallback>().single.network,
          'Pangle',
        );
        expect(
          lateShowCallbacks.whereType<AdPaidCallback>().single.network,
          'Pangle',
        );
        expect(
          lateShowCallbacks.whereType<AdClosedCallback>().single.network,
          'Pangle',
        );

        // 2. Timeout without onLateAdLoaded: late result disposes immediately.
        final timedOutNoCallback = await adapter.load(
          placement: const PlacementType('open'),
          unit: _unit(AdType.open, 'open-slot-no-cb'),
          timeout: const Duration(milliseconds: 20),
          eventName: 'timeout_no_cb',
        );
        expect(timedOutNoCallback.isSuccess, isFalse);
        final noCbHandle =
            (harness.calls.where((c) => c.method == 'loadAd').last.arguments
                    as Map)['adHandle']
                as String;
        loadCompleters.last.complete({
          'network': 'Pangle',
          'revenue': 0.001,
          'currency': 'USD',
        });
        await Future<void>.delayed(Duration.zero);
        expect(
          harness.calls.any(
            (c) =>
                c.method == 'disposeAd' &&
                (c.arguments as Map)['adHandle'] == noCbHandle,
          ),
          isTrue,
        );

        // 3. Hard cancellation even with onLateAdLoaded: disposes immediately.
        var cancelLateCalled = false;
        final token = CancellationToken();
        final cancelFuture = adapter.load(
          placement: const PlacementType('open'),
          unit: _unit(AdType.open, 'open-slot-2'),
          timeout: const Duration(seconds: 5),
          eventName: 'cancel_test',
          cancellationToken: token,
          onLateAdLoaded: (_, _, _) => cancelLateCalled = true,
        );
        await Future<void>.delayed(Duration.zero);
        token.cancel();
        final cancelled = await cancelFuture;
        expect(cancelled.isSuccess, isFalse);
        expect(cancelled.error, 'cancelled');

        final cancelledHandle =
            (harness.calls.where((c) => c.method == 'loadAd').last.arguments
                    as Map)['adHandle']
                as String;
        loadCompleters.last.complete({
          'network': 'Pangle',
          'revenue': 0.002,
          'currency': 'USD',
        });
        await Future<void>.delayed(Duration.zero);

        expect(cancelLateCalled, isFalse);
        expect(
          harness.calls.any(
            (c) =>
                c.method == 'disposeAd' &&
                (c.arguments as Map)['adHandle'] == cancelledHandle,
          ),
          isTrue,
        );
      },
    );

    test(
      'keeps network consistent across load, show, paid, and subsequent events',
      () async {
        final harness = _PangleTestHarness(binding);
        addTearDown(harness.dispose);

        // Case A: each event uses the network parsed from that SDK callback.
        harness.methodHandlers['loadAd'] = (call) async => <String, Object?>{
          'network': 'Mintegral',
          'revenue': 0.003,
          'currency': 'USD',
        };

        final platform = PanglePlatform(appId: 'app-1');
        addTearDown(platform.dispose);
        await platform.init();

        final adapter = platform.fullscreenAdapters.firstWhere(
          (a) => a.type == AdType.rewarded,
        );
        final loadedA = await adapter.load(
          placement: const PlacementType('reward'),
          unit: _unit(AdType.rewarded, 'slot-a'),
          timeout: const Duration(seconds: 2),
          eventName: 'case_a',
        );
        final hA = loadedA.ad! as PangleAdHandle;
        final cbA = <AdRawCallback>[];
        final showA = adapter.show(
          placement: const PlacementType('reward'),
          eventName: 'case_a',
          ad: hA,
          onCallback: cbA.add,
        );
        await Future<void>.delayed(Duration.zero);

        await harness.emitEvent({
          'adHandle': hA.adHandle,
          'event': 'showed',
          'network': 'Unity',
        });
        await harness.emitEvent({
          'adHandle': hA.adHandle,
          'event': 'clicked',
          'network': 'Pangle',
        });
        await harness.emitEvent({
          'adHandle': hA.adHandle,
          'event': 'paid',
          'network': 'Moloco',
          'revenue': 0.003,
          'currency': 'USD',
        });
        await harness.emitEvent({
          'adHandle': hA.adHandle,
          'event': 'rewarded',
          'network': 'Bigo',
          'rewardAmount': 2,
          'rewardName': 'stars',
        });
        await harness.emitEvent({
          'adHandle': hA.adHandle,
          'event': 'dismissed',
          'network': 'Mintegral',
        });
        expect((await showA).shown, isTrue);

        expect(cbA.whereType<AdShowedCallback>().single.network, 'Unity');
        expect(cbA.whereType<AdClickedCallback>().single.network, 'Pangle');
        expect(cbA.whereType<AdPaidCallback>().single.network, 'Moloco');
        expect(cbA.whereType<AdRewardedCallback>().single.network, 'Bigo');
        expect(cbA.whereType<AdClosedCallback>().single.network, 'Mintegral');

        // Case B: load omits network, so events use their own SDK network when present.
        harness.methodHandlers['loadAd'] = (call) async => <String, Object?>{
          'revenue': 0.002,
          'currency': 'USD',
        };
        final loadedB = await adapter.load(
          placement: const PlacementType('reward'),
          unit: _unit(AdType.rewarded, 'slot-b'),
          timeout: const Duration(seconds: 2),
          eventName: 'case_b',
        );
        expect(loadedB.network, isNull);
        final hB = loadedB.ad! as PangleAdHandle;
        final cbB = <AdRawCallback>[];
        final showB = adapter.show(
          placement: const PlacementType('reward'),
          eventName: 'case_b',
          ad: hB,
          onCallback: cbB.add,
        );
        await Future<void>.delayed(Duration.zero);

        await harness.emitEvent({'adHandle': hB.adHandle, 'event': 'showed'});
        await harness.emitEvent({
          'adHandle': hB.adHandle,
          'event': 'paid',
          'network': 'Moloco',
          'revenue': 0.004,
          'currency': 'USD',
        });
        await harness.emitEvent({'adHandle': hB.adHandle, 'event': 'clicked'});
        await harness.emitEvent({
          'adHandle': hB.adHandle,
          'event': 'rewarded',
          'rewardAmount': 1,
          'rewardName': 'coin',
        });
        await harness.emitEvent({
          'adHandle': hB.adHandle,
          'event': 'dismissed',
        });
        expect((await showB).shown, isTrue);

        expect(cbB.whereType<AdShowedCallback>().single.network, isNull);
        expect(cbB.whereType<AdPaidCallback>().single.network, 'Moloco');
        expect(cbB.whereType<AdClickedCallback>().single.network, 'Moloco');
        expect(cbB.whereType<AdRewardedCallback>().single.network, 'Moloco');
        expect(cbB.whereType<AdClosedCallback>().single.network, 'Moloco');
      },
    );

    test('dedups lifecycle events and emits reward only on rewarded', () async {
      final harness = _PangleTestHarness(binding);
      addTearDown(harness.dispose);

      harness.methodHandlers['loadAd'] = (call) async => <String, Object?>{
        'network': 'Pangle',
        'revenue': 0.004,
        'currency': 'USD',
      };

      final platform = PanglePlatform(appId: 'app-1');
      addTearDown(platform.dispose);
      await platform.init();

      final adapter = platform.fullscreenAdapters.firstWhere(
        (a) => a.type == AdType.rewarded,
      );
      final loaded = await adapter.load(
        placement: const PlacementType('reward'),
        unit: _unit(AdType.rewarded, 'reward-slot'),
        timeout: const Duration(seconds: 2),
        eventName: 'reward',
      );
      final handle = loaded.ad! as PangleAdHandle;

      var showedCount = 0;
      var closedCount = 0;
      final callbacks = <AdRawCallback>[];
      final showFuture = adapter.show(
        placement: const PlacementType('reward'),
        eventName: 'reward',
        ad: handle,
        onAdShowed: () => showedCount++,
        onClosed: () => closedCount++,
        onCallback: callbacks.add,
      );
      await Future<void>.delayed(Duration.zero);

      await harness.emitEvent({'adHandle': handle.adHandle, 'event': 'showed'});
      await harness.emitEvent({'adHandle': handle.adHandle, 'event': 'showed'});
      await harness.emitEvent({
        'adHandle': handle.adHandle,
        'event': 'clicked',
      });
      await harness.emitEvent({
        'adHandle': handle.adHandle,
        'event': 'rewardFailed',
        'errorCode': 101,
        'errorMessage': 'verify failed',
      });
      expect(callbacks.whereType<AdRewardedCallback>(), isEmpty);

      await harness.emitEvent({
        'adHandle': handle.adHandle,
        'event': 'rewarded',
        'rewardAmount': 5,
        'rewardName': 'gems',
      });
      await harness.emitEvent({
        'adHandle': handle.adHandle,
        'event': 'rewarded',
        'rewardAmount': 5,
        'rewardName': 'gems',
      });
      await harness.emitEvent({
        'adHandle': handle.adHandle,
        'event': 'paid',
        'revenue': 0.004,
        'currency': 'USD',
      });
      await harness.emitEvent({
        'adHandle': handle.adHandle,
        'event': 'paid',
        'revenue': 0.004,
        'currency': 'USD',
      });
      await harness.emitEvent({
        'adHandle': handle.adHandle,
        'event': 'dismissed',
      });
      await harness.emitEvent({
        'adHandle': handle.adHandle,
        'event': 'dismissed',
      });

      expect((await showFuture).shown, isTrue);
      expect(showedCount, 1);
      expect(closedCount, 1);
      expect(callbacks.whereType<AdShowedCallback>(), hasLength(1));
      expect(callbacks.whereType<AdClickedCallback>(), hasLength(1));
      expect(callbacks.whereType<AdRewardedCallback>(), hasLength(1));
      expect(callbacks.whereType<AdPaidCallback>(), hasLength(1));
      expect(callbacks.whereType<AdClosedCallback>(), hasLength(1));
    });

    test(
      'does not emit reward on dismissed when reward was not granted',
      () async {
        final harness = _PangleTestHarness(binding);
        addTearDown(harness.dispose);

        harness.methodHandlers['loadAd'] = (call) async => <String, Object?>{
          'network': 'Pangle',
          'revenue': 0.001,
          'currency': 'USD',
        };

        final platform = PanglePlatform(appId: 'app-1');
        addTearDown(platform.dispose);
        await platform.init();

        final adapter = platform.fullscreenAdapters.firstWhere(
          (a) => a.type == AdType.rewarded,
        );
        final loaded = await adapter.load(
          placement: const PlacementType('reward'),
          unit: _unit(AdType.rewarded, 'reward-slot'),
          timeout: const Duration(seconds: 2),
          eventName: 'reward',
        );
        final handle = loaded.ad! as PangleAdHandle;

        final callbacks = <AdRawCallback>[];
        final showFuture = adapter.show(
          placement: const PlacementType('reward'),
          eventName: 'reward',
          ad: handle,
          onCallback: callbacks.add,
        );
        await Future<void>.delayed(Duration.zero);

        await harness.emitEvent({
          'adHandle': handle.adHandle,
          'event': 'showed',
        });
        await harness.emitEvent({
          'adHandle': handle.adHandle,
          'event': 'dismissed',
        });

        expect((await showFuture).shown, isTrue);
        expect(callbacks.whereType<AdRewardedCallback>(), isEmpty);
      },
    );

    test('handles isReady=false and showFailed with dedup', () async {
      final harness = _PangleTestHarness(binding);
      addTearDown(harness.dispose);

      harness.methodHandlers['loadAd'] = (call) async => <String, Object?>{
        'network': 'Pangle',
        'revenue': 0.002,
        'currency': 'USD',
      };

      final platform = PanglePlatform(appId: 'app-1');
      addTearDown(platform.dispose);
      await platform.init();

      final adapter = platform.fullscreenAdapters.firstWhere(
        (a) => a.type == AdType.interstitial,
      );

      // 1. isReady == false
      harness.methodHandlers['isReady'] = (call) async => false;
      final loaded1 = await adapter.load(
        placement: const PlacementType('inter'),
        unit: _unit(AdType.interstitial, 's1'),
        timeout: const Duration(seconds: 2),
        eventName: 'e1',
      );
      final cb1 = <AdRawCallback>[];
      final res1 = await adapter.show(
        placement: const PlacementType('inter'),
        eventName: 'e1',
        ad: loaded1.ad!,
        onCallback: cb1.add,
      );
      expect(res1.shown, isFalse);
      expect(res1.errorReason, 'ad_not_ready');
      expect(cb1.whereType<AdShowFailedCallback>(), hasLength(1));
      expect(harness.calls.where((c) => c.method == 'showAd'), isEmpty);

      // 2. showFailed event + duplicate showFailed
      harness.methodHandlers['isReady'] = (call) async => true;
      final loaded2 = await adapter.load(
        placement: const PlacementType('inter'),
        unit: _unit(AdType.interstitial, 's2'),
        timeout: const Duration(seconds: 2),
        eventName: 'e2',
      );
      final h2 = loaded2.ad! as PangleAdHandle;
      final cb2 = <AdRawCallback>[];
      final show2 = adapter.show(
        placement: const PlacementType('inter'),
        eventName: 'e2',
        ad: h2,
        onCallback: cb2.add,
      );
      await Future<void>.delayed(Duration.zero);

      await harness.emitEvent({
        'adHandle': h2.adHandle,
        'event': 'showFailed',
        'errorCode': 404,
        'errorMessage': 'presentation failed',
      });
      await harness.emitEvent({
        'adHandle': h2.adHandle,
        'event': 'showFailed',
        'errorCode': 404,
        'errorMessage': 'presentation failed',
      });

      final res2 = await show2;
      expect(res2.shown, isFalse);
      expect(res2.errorReason, 'presentation failed');
      expect(cb2.whereType<AdShowFailedCallback>(), hasLength(1));
      expect(cb2.whereType<AdShowFailedCallback>().single.errorCode, 404);

      // 3. String errorCode emitted by iOS/Android native plugins
      final loaded3 = await adapter.load(
        placement: const PlacementType('inter'),
        unit: _unit(AdType.interstitial, 's3'),
        timeout: const Duration(seconds: 2),
        eventName: 'e3',
      );
      final h3 = loaded3.ad! as PangleAdHandle;
      final cb3 = <AdRawCallback>[];
      final show3 = adapter.show(
        placement: const PlacementType('inter'),
        eventName: 'e3',
        ad: h3,
        onCallback: cb3.add,
      );
      await Future<void>.delayed(Duration.zero);

      await harness.emitEvent({
        'adHandle': h3.adHandle,
        'event': 'showFailed',
        'errorCode': '-40006',
        'errorMessage': 'ad expired',
      });

      final res3 = await show3;
      expect(res3.shown, isFalse);
      expect(res3.errorReason, 'ad expired');
      expect(cb3.whereType<AdShowFailedCallback>().single.errorCode, -40006);
    });
  });

  group('Late revenue retention & 30s expiry', () {
    testWidgets(
      'retains context for 30s default so late paid maps without polluting next show and expires after 30s',
      (tester) async {
        final harness = _PangleTestHarness(binding);
        addTearDown(harness.dispose);

        harness.methodHandlers['loadAd'] = (call) async => <String, Object?>{
          'network': 'Mintegral',
          'revenue': 0.003,
          'currency': 'USD',
        };

        final platform = PanglePlatform(appId: 'app-1');
        addTearDown(platform.dispose);
        expect(platform.lateRevenueRetention, const Duration(seconds: 30));
        await platform.init();

        final adapter = platform.fullscreenAdapters.firstWhere(
          (a) => a.type == AdType.interstitial,
        );

        final load1 = await adapter.load(
          placement: const PlacementType('inter'),
          unit: _unit(AdType.interstitial, 'slot-a'),
          timeout: const Duration(seconds: 2),
          eventName: 'show_1',
        );
        final h1 = load1.ad! as PangleAdHandle;
        final cb1 = <AdRawCallback>[];
        final show1Future = adapter.show(
          placement: const PlacementType('inter'),
          eventName: 'show_1',
          ad: h1,
          onCallback: cb1.add,
        );
        await tester.pump();

        harness.emitEventSync({'adHandle': h1.adHandle, 'event': 'showed'});
        harness.emitEventSync({'adHandle': h1.adHandle, 'event': 'dismissed'});
        await tester.pump();

        // Show future releases immediately on dismissed.
        expect((await show1Future).shown, isTrue);

        // Start a second show on a different adHandle before late paid arrives.
        final load2 = await adapter.load(
          placement: const PlacementType('inter'),
          unit: _unit(AdType.interstitial, 'slot-a'),
          timeout: const Duration(seconds: 2),
          eventName: 'show_2',
        );
        final h2 = load2.ad! as PangleAdHandle;
        final cb2 = <AdRawCallback>[];
        final show2Future = adapter.show(
          placement: const PlacementType('inter'),
          eventName: 'show_2',
          ad: h2,
          onCallback: cb2.add,
        );
        await tester.pump();

        // Advance 20s (< 30s): late paid for h1 must route to h1 and not h2.
        await tester.pump(const Duration(seconds: 20));
        harness.emitEventSync({
          'adHandle': h1.adHandle,
          'event': 'paid',
          'revenue': 0.003,
          'currency': 'USD',
        });
        await tester.pump();

        expect(cb1.whereType<AdPaidCallback>(), hasLength(1));
        expect(cb1.whereType<AdPaidCallback>().single.valueMicros, 3000.0);
        expect(cb2.whereType<AdPaidCallback>(), isEmpty);

        // Advance past 30s retention from h1 dismiss: h1 is disposed.
        await tester.pump(const Duration(seconds: 11));
        expect(
          harness.calls.any(
            (c) =>
                c.method == 'disposeAd' &&
                (c.arguments as Map)['adHandle'] == h1.adHandle,
          ),
          isTrue,
        );

        // Finish h2 show, then verify h2 expires at 30s and ignores paid after expiry.
        harness.emitEventSync({'adHandle': h2.adHandle, 'event': 'dismissed'});
        await tester.pump();
        expect((await show2Future).shown, isTrue);

        await tester.pump(const Duration(seconds: 31));
        harness.emitEventSync({
          'adHandle': h2.adHandle,
          'event': 'paid',
          'revenue': 0.003,
          'currency': 'USD',
        });
        await tester.pump();
        expect(cb2.whereType<AdPaidCallback>(), isEmpty);
      },
    );
  });

  group('AdPlugin integration', () {
    test(
      'reports estimatedRevenue on loadSucceeded and full lifecycle events',
      () async {
        final harness = _PangleTestHarness(binding);
        addTearDown(harness.dispose);

        harness.methodHandlers['loadAd'] = (call) async => <String, Object?>{
          'network': 'AppLovin',
          'revenue': 0.003,
          'currency': 'USD',
        };

        final events = <AdEvent>[];
        final platform = PanglePlatform(
          appId: 'app-1',
          lateRevenueRetention: const Duration(milliseconds: 80),
        );
        final plugin = AdPlugin(
          config: {
            'load_timeout': 5,
            'ad_cd': 0,
            'common_placements': ['behavior'],
            'behavior': [
              {
                'source': 'pangle',
                'type': 'rewarded',
                'id': 'pangle-reward-1',
                'weight': 10,
              },
            ],
          },
          platforms: [platform],
          onEvent: events.add,
        );
        addTearDown(plugin.dispose);
        addTearDown(platform.dispose);

        await plugin.init();
        final preloaded = await plugin.preload(
          const PlacementType('behavior'),
          eventName: 'warm_load',
        );
        expect(preloaded, isTrue);

        final loadSucceeded = events.singleWhere(
          (e) => e.eventType == AdEventType.loadSucceeded,
        );
        expect(loadSucceeded.source, AdSource.pangle);
        expect(loadSucceeded.network, 'AppLovin');
        expect(loadSucceeded.estimatedRevenue, 3000.0);

        final showFuture = plugin.show(
          const PlacementType('behavior'),
          eventName: 'watch_video',
        );
        await Future<void>.delayed(Duration.zero);

        final adHandle =
            (harness.calls.singleWhere((c) => c.method == 'showAd').arguments
                    as Map)['adHandle']
                as String;
        await harness.emitEvent({'adHandle': adHandle, 'event': 'showed'});
        await harness.emitEvent({
          'adHandle': adHandle,
          'event': 'rewarded',
          'rewardAmount': 1,
          'rewardName': 'ticket',
        });
        await harness.emitEvent({'adHandle': adHandle, 'event': 'dismissed'});

        expect((await showFuture).shown, isTrue);

        // Late paid after dismissed still attributes via AdPlugin event pipeline.
        await harness.emitEvent({
          'adHandle': adHandle,
          'event': 'paid',
          'revenue': 0.003,
          'currency': 'USD',
        });

        final income = events.singleWhere(
          (e) => e.eventType == AdEventType.income,
        );
        expect(income.source, AdSource.pangle);
        expect(income.network, 'AppLovin');
        expect(income.revenue, 3000.0);
        expect(income.estimatedRevenue, 3000.0);
        expect(income.currency, 'USD');
        expect(income.eventName, 'watch_video');
      },
    );

    test(
      'AdPlugin caches late ad after load timeout and shows it in next scene',
      () async {
        final harness = _PangleTestHarness(binding);
        addTearDown(harness.dispose);

        final loadCompleter = Completer<Map<String, Object?>>();
        harness.methodHandlers['loadAd'] = (_) => loadCompleter.future;

        final events = <AdEvent>[];
        final platform = PanglePlatform(appId: 'app-1');
        final plugin = AdPlugin(
          config: {
            'load_timeout': 0,
            'ad_cd': 0,
            'common_placements': ['behavior'],
            'behavior': [
              {
                'source': 'pangle',
                'type': 'interstitial',
                'id': 'pangle-inter-late',
                'weight': 10,
              },
            ],
          },
          platforms: [platform],
          onEvent: events.add,
        );
        addTearDown(plugin.dispose);
        addTearDown(platform.dispose);

        await plugin.init();

        // Preload times out immediately (0s timeout), while native load stays active.
        final preloaded = await plugin.preload(
          const PlacementType('behavior'),
          eventName: 'cold_timeout',
        );
        expect(preloaded, isFalse);
        expect(harness.calls.where((c) => c.method == 'disposeAd'), isEmpty);

        // Native load resolves late -> AdLoaderService._handleLateAd caches it.
        loadCompleter.complete({
          'network': 'Bigo',
          'revenue': 0.003,
          'currency': 'USD',
        });
        await Future<void>.delayed(Duration.zero);

        // Next scene show() consumes the late-cached ad and succeeds.
        final showFuture = plugin.show(
          const PlacementType('behavior'),
          eventName: 'next_scene',
        );
        await Future<void>.delayed(Duration.zero);

        final adHandle =
            (harness.calls.singleWhere((c) => c.method == 'showAd').arguments
                    as Map)['adHandle']
                as String;
        await harness.emitEvent({'adHandle': adHandle, 'event': 'showed'});
        await harness.emitEvent({
          'adHandle': adHandle,
          'event': 'paid',
          'revenue': 0.003,
          'currency': 'USD',
        });
        await harness.emitEvent({'adHandle': adHandle, 'event': 'dismissed'});

        expect((await showFuture).shown, isTrue);
        final showSuccess = events.singleWhere(
          (e) => e.eventType == AdEventType.showSuccess,
        );
        expect(showSuccess.network, 'Bigo');
        final income = events.singleWhere(
          (e) => e.eventType == AdEventType.income,
        );
        expect(income.network, 'Bigo');
        expect(income.revenue, 3000.0);
      },
    );

    test(
      'show() returns failure immediately if platform is disposed while awaiting isReady',
      () async {
        final harness = _PangleTestHarness(binding);
        addTearDown(harness.dispose);

        final isReadyCompleter = Completer<bool>();
        harness.methodHandlers['isReady'] = (_) => isReadyCompleter.future;

        final platform = PanglePlatform(appId: 'app-1');
        await platform.init();

        final adapter = platform.fullscreenAdapters.singleWhere(
          (a) => a.type == AdType.interstitial,
        );
        final loadResult = await adapter.load(
          placement: const PlacementType('behavior'),
          unit: const AdUnitConfig(
            source: AdSource.pangle,
            weight: 1,
            type: AdType.interstitial,
            id: 'slot-1',
          ),
          timeout: const Duration(seconds: 5),
          eventName: 'test_load',
        );
        expect(loadResult.isSuccess, isTrue);

        final showFuture = adapter.show(
          placement: const PlacementType('behavior'),
          eventName: 'test_show',
          ad: loadResult.ad!,
        );
        await Future<void>.delayed(Duration.zero);

        platform.dispose();
        isReadyCompleter.complete(true);

        final showResult = await showFuture;
        expect(showResult.shown, isFalse);
        expect(showResult.errorReason, 'invalid_pangle_fullscreen_handle');
        expect(harness.calls.where((c) => c.method == 'showAd'), isEmpty);
      },
    );
  });
}
