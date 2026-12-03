import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_ad_admob/flutter_ad_admob.dart' show AdmobConsent;
import 'package:flutter_ad_core/flutter_ad_core.dart';
import 'package:flutter_ad_plugin_example/demo_menu_page.dart';
import 'package:flutter_ad_plugin_example/demo_platforms.dart';
import 'package:flutter_ad_plugin_example/integration_templates.dart';
import 'package:flutter_ad_plugin_example/platform_ad_test_page.dart';
import 'package:flutter_ad_plugin_example/platform_test_config.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test(
    'business placements mix all available sources and test placements stay isolated',
    () {
      final parser = AdConfigParser();
      final business = parser.parse(localAdConfig);
      for (final placement in ['open', 'level_h']) {
        expect(
          business.placements[PlacementType(placement)]!
              .map((unit) => unit.source)
              .toSet(),
          {AdSource.admob, AdSource.topon, AdSource.pangle},
        );
      }
      expect(
        business.placements[const PlacementType('behavior')]!
            .map((unit) => unit.source)
            .toSet(),
        {AdSource.admob, AdSource.topon, AdSource.pangle, AdSource.cloudx},
      );

      final fallback = parser.parse(
        businessAdConfig(
          includeMax: false,
          includeTopon: false,
          includePangle: false,
          includeCloudx: false,
        ),
      );
      expect(
        fallback.placements.values
            .expand((units) => units)
            .map((unit) => unit.source)
            .toSet(),
        {AdSource.admob},
      );

      for (final platform in AdTestPlatform.values) {
        final testConfig = platform == AdTestPlatform.max
            ? const PlatformTestConfig(
                platform: AdTestPlatform.max,
                source: 'max',
                sdkKey: 'sample-key',
                openId: 'max-open',
                interstitialId: 'max-interstitial',
                rewardedId: 'max-rewarded',
                bannerId: 'max-banner',
                nativeId: 'max-native',
              )
            : platformTestConfig(platform);
        final config = parser.parse(singlePlatformAdConfig(testConfig));
        expect(config.highValuePlacement, isNull);
        final formats = testFormats(testConfig);
        expect(
          config.placements.keys.map((placement) => placement.name),
          formats.map((format) => format.name),
        );
        for (final format in formats) {
          final unit = config.placements[PlacementType(format.name)]!.single;
          expect(unit.source.name, testConfig.source);
          expect(unit.id, format.unitId(testConfig));
        }
      }
    },
  );

  testWidgets('menu keeps all five debuggers and opens isolated test pages', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(800, 1100));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final platforms = _DemoPlatforms();
    await tester.pumpWidget(
      MaterialApp(
        home: DemoMenuPage(
          platforms: platforms,
          businessPage: (_) => const Scaffold(body: Text('业务页')),
        ),
      ),
    );

    expect(find.text('打开 Debug UI'), findsNWidgets(5));
    for (final source in AdTestPlatform.values) {
      final config = platformTestConfig(source);
      final row = find.ancestor(
        of: find.text(config.displayName),
        matching: find.byType(ListTile),
      );
      final button = find.descendant(
        of: row,
        matching: find.text('打开 Debug UI'),
      );
      await tester.ensureVisible(button);
      platforms.openedDebugger = null;
      await tester.tap(button);
      await tester.pumpAndSettle();

      final missing = config.missingDebuggerValues;
      if (missing.isEmpty) {
        expect(platforms.openedDebugger, source);
      } else {
        expect(platforms.openedDebugger, isNull);
        expect(
          find.text('请通过 --dart-define 配置 ${missing.join('、')}'),
          findsOneWidget,
        );
        ScaffoldMessenger.of(tester.element(row)).hideCurrentSnackBar();
        await tester.pumpAndSettle();
      }
    }

    for (final platform in AdTestPlatform.values) {
      final config = platformTestConfig(platform);
      final entry = find.text('${config.displayName} 广告测试').hitTestable();
      await tester.scrollUntilVisible(
        entry,
        -250,
        scrollable: find.byType(Scrollable),
      );
      await tester.tap(entry);
      await tester.pumpAndSettle();
      final missing = config.missingTestValues;
      if (missing.isNotEmpty) {
        expect(
          find.text('请通过 --dart-define 配置 ${missing.join('、')}'),
          findsOneWidget,
        );
        ScaffoldMessenger.of(tester.element(entry)).hideCurrentSnackBar();
        await tester.pumpAndSettle();
        continue;
      }

      expect(platforms.initialized.last, platform);
      expect(
        find.text(testFormats(config).first.unitId(config)),
        findsOneWidget,
      );
      expect(find.text('加载').hitTestable(), findsWidgets);
      expect(find.text('展示').hitTestable(), findsWidgets);

      await tester.pageBack();
      await tester.pumpAndSettle();
    }

    final businessEntry = find.text('混合业务测试').hitTestable();
    await tester.scrollUntilVisible(
      businessEntry,
      -250,
      scrollable: find.byType(Scrollable),
    );
    await tester.tap(businessEntry);
    await tester.pumpAndSettle();
    expect(find.text('业务页'), findsOneWidget);
  });

  testWidgets(
    'menu renders AdMob UMP privacy options button only when UMP requires it',
    (tester) async {
      final binding = TestWidgetsFlutterBinding.ensureInitialized();
      const umpChannel = 'plugins.flutter.io/google_mobile_ads/ump';
      var privacyRequirementStatus = 0; // notRequired
      binding.defaultBinaryMessenger.setMockMessageHandler(umpChannel, (
        ByteData? message,
      ) async {
        final method =
            const StandardMessageCodec().readValue(ReadBuffer(message!))
                as String;
        return switch (method) {
          'ConsentInformation#getPrivacyOptionsRequirementStatus' =>
            const StandardMethodCodec().encodeSuccessEnvelope(
              privacyRequirementStatus,
            ),
          'ConsentInformation#canRequestAds' =>
            const StandardMethodCodec().encodeSuccessEnvelope(true),
          _ => const StandardMethodCodec().encodeSuccessEnvelope(null),
        };
      });
      addTearDown(
        () => binding.defaultBinaryMessenger.setMockMessageHandler(
          umpChannel,
          null,
        ),
      );

      final consent = AdmobConsent();
      await tester.pumpWidget(
        MaterialApp(
          home: DemoMenuPage(
            platforms: _DemoPlatforms(),
            consent: consent,
            businessPage: (_) => const SizedBox.shrink(),
          ),
        ),
      );
      await tester.scrollUntilVisible(
        find.text('重置 UMP 状态（测试用）'),
        250,
        scrollable: find.byType(Scrollable),
      );
      await tester.pumpAndSettle();

      expect(find.text('隐私与合规（AdMob UMP）'), findsOneWidget);
      expect(find.text('刷新 / 触发 UMP 同意'), findsOneWidget);
      expect(find.text('重置 UMP 状态（测试用）'), findsOneWidget);
      // 非欧盟 / notRequired 地区不应显示隐私协议入口。
      expect(find.text('隐私设置（查看协议）'), findsNothing);

      // 切换为欧盟/required 状态并刷新，界面应立即显示隐私协议入口。
      privacyRequirementStatus = 1;
      await consent.isPrivacyOptionsRequired();
      await tester.pumpAndSettle();
      expect(find.text('隐私设置（查看协议）'), findsOneWidget);
    },
  );

  testWidgets(
    'single-platform AdMob test page runs SDK init and show without UMP blocking when no form is open',
    (tester) async {
      final binding = TestWidgetsFlutterBinding.ensureInitialized();
      const umpChannel = 'plugins.flutter.io/google_mobile_ads/ump';
      final methodCalls = <String>[];
      binding.defaultBinaryMessenger.setMockMessageHandler(umpChannel, (
        ByteData? message,
      ) async {
        final method =
            const StandardMessageCodec().readValue(ReadBuffer(message!))
                as String;
        methodCalls.add(method);
        return switch (method) {
          'ConsentInformation#canRequestAds' =>
            const StandardMethodCodec().encodeSuccessEnvelope(false),
          'ConsentInformation#getPrivacyOptionsRequirementStatus' =>
            const StandardMethodCodec().encodeSuccessEnvelope(0),
          _ => const StandardMethodCodec().encodeSuccessEnvelope(null),
        };
      });
      addTearDown(
        () => binding.defaultBinaryMessenger.setMockMessageHandler(
          umpChannel,
          null,
        ),
      );

      final platforms = _DemoPlatforms();
      await tester.pumpWidget(
        MaterialApp(
          home: PlatformAdTestPage(
            config: platformTestConfig(AdTestPlatform.admob),
            platforms: platforms,
            consent: AdmobConsent(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(
        methodCalls,
        contains('ConsentInformation#requestConsentInfoUpdate'),
      );
      expect(platforms.initialized, [AdTestPlatform.admob]);

      await tester.tap(find.text('展示').first);
      await tester.pumpAndSettle();
      expect(find.text('UMP 未授权或弹窗展示中，已拦截展示'), findsNothing);
      expect(find.text('UMP 同意表单展示中，已跳过展示'), findsNothing);
      expect(find.textContaining('展示失败'), findsOneWidget);
    },
  );
}

class _DemoPlatforms extends DemoPlatforms {
  final initialized = <AdTestPlatform>[];
  AdTestPlatform? openedDebugger;

  @override
  Future<AdPlatform> initialize(AdTestPlatform source) async {
    initialized.add(source);
    return _TestPlatform(AdSource(source.name));
  }

  @override
  Future<void> openDebugger(
    AdTestPlatform source, {
    required void Function(String) onAdMobError,
  }) async {
    openedDebugger = source;
  }
}

class _TestPlatform extends AdPlatform {
  _TestPlatform(this.source);

  @override
  final AdSource source;

  @override
  List<FullscreenAdAdapter> get fullscreenAdapters => [];

  @override
  List<InlineAdAdapter> get inlineAdapters => [];

  @override
  Future<void> init() async {}
}
