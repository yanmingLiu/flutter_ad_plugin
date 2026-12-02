import 'package:flutter/material.dart';
import 'package:flutter_ad_core/flutter_ad_core.dart';
import 'package:flutter_ad_core/platform.dart'
    show FullscreenAdAdapter, InlineAdAdapter;
import 'package:flutter_ad_plugin_example/demo_menu_page.dart';
import 'package:flutter_ad_plugin_example/demo_platforms.dart';
import 'package:flutter_ad_plugin_example/integration_templates.dart';
import 'package:flutter_ad_plugin_example/platform_test_config.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('business placements mix sources and test placements stay isolated', () {
    final parser = AdConfigParser();
    final business = parser.parse(localAdConfig);
    for (final placement in ['open', 'behavior', 'level_h']) {
      expect(
        business.placements[PlacementType(placement)]!
            .map((unit) => unit.source)
            .toSet(),
        {AdSource.admob, AdSource.pangle},
      );
    }

    final fallback = parser.parse(businessAdConfig(includePangle: false));
    expect(
      fallback.placements.values
          .expand((units) => units)
          .map((unit) => unit.source)
          .toSet(),
      {AdSource.admob},
    );

    for (final platform in [
      AdTestPlatform.admob,
      AdTestPlatform.pangle,
      AdTestPlatform.topon,
      AdTestPlatform.cloudx,
    ]) {
      final testConfig = platformTestConfig(platform);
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
  });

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

    for (final platform in [
      AdTestPlatform.admob,
      AdTestPlatform.pangle,
      AdTestPlatform.topon,
      AdTestPlatform.cloudx,
    ]) {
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
