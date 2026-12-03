import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_ad_admob/flutter_ad_admob.dart' show AdmobConsent;
import 'package:flutter_ad_core/flutter_ad_core.dart';

import 'demo_platforms.dart';
import 'integration_templates.dart';
import 'platform_test_config.dart';

class PlatformAdTestPage extends StatefulWidget {
  const PlatformAdTestPage({
    super.key,
    required this.config,
    required this.platforms,
    this.consent,
  });

  final PlatformTestConfig config;
  final DemoPlatforms platforms;
  final AdmobConsent? consent;

  @override
  State<PlatformAdTestPage> createState() => _PlatformAdTestPageState();
}

class _PlatformAdTestPageState extends State<PlatformAdTestPage> {
  AdPlugin? _engine;
  String? _initError;
  TestAdFormat? _busy;
  final _results = <TestAdFormat, String>{};
  final _previews = <TestAdFormat, Object>{};
  final _events = <String, AdEvent>{};

  @override
  void initState() {
    super.initState();
    unawaited(_initialize());
  }

  Future<void> _initialize() async {
    if (mounted && _initError != null) {
      setState(() => _initError = null);
    }
    try {
      // UMP 同意同步与 AdMob SDK 初始化并发执行，不阻塞初始化、预加载与展示。
      final consent = widget.consent;
      if (widget.config.platform == AdTestPlatform.admob && consent != null) {
        unawaited(consent.gatherConsent());
      }

      final platform = await widget.platforms.initialize(
        widget.config.platform,
      );
      if (!mounted) return;
      final engine = AdPlugin(
        config: singlePlatformAdConfig(widget.config),
        platforms: [DemoPlatformView(platform)],
        onEvent: (event) {
          final placement = event.placementName;
          if (!mounted || placement == null) return;
          setState(() => _events[placement] = event);
        },
        verboseLogging: true,
      );
      await engine.init();
      if (!mounted) {
        await engine.dispose();
        return;
      }
      setState(() => _engine = engine);
    } catch (error) {
      if (mounted) setState(() => _initError = '$error');
    }
  }

  @override
  void dispose() {
    unawaited(_engine?.dispose());
    super.dispose();
  }

  Future<void> _run(TestAdFormat format, {required bool show}) async {
    final engine = _engine;
    if (engine == null || _busy != null) return;
    setState(() {
      _busy = format;
      _results[format] = show ? '正在展示…' : '正在加载…';
      _events.remove(format.name);
    });
    final placement = format.name;
    final eventName = 'test_${show ? 'show' : 'load'}_$placement';
    String result;

    try {
      if (!show) {
        if (_previews.containsKey(format)) {
          setState(() => _previews.remove(format));
          await WidgetsBinding.instance.endOfFrame;
          if (!mounted) return;
          if (format.isNative) {
            engine.disposeNativeAd(placement);
          } else {
            engine.disposeBannerAd(placement);
          }
        }
        final loaded = switch (format) {
          TestAdFormat.banner => await engine.loadBanner(
            placement,
            eventName: eventName,
          ),
          _ when format.isNative => await engine.loadNative(
            placement,
            eventName: eventName,
          ),
          _ => await engine.preload(placement, eventName: eventName),
        };
        result = loaded ? '加载就绪' : '本次加载未就绪';
      } else if (format == TestAdFormat.banner || format.isNative) {
        final ad = format.isNative
            ? engine.getNativeAd(placement, eventName: eventName)
            : engine.getBannerAd(placement, eventName: eventName);
        if (ad != null) _previews[format] = ad;
        result = ad == null ? '无可展示广告，请先加载' : '已挂载到页面';
      } else {
        final shown = await engine.show(
          placement,
          context: context,
          eventName: eventName,
        );
        result = shown.shown
            ? '已展示并关闭'
            : '展示失败：${shown.errorReason ?? '无就绪广告'}';
      }
    } catch (error) {
      result = '操作失败：$error';
    }

    if (!mounted) return;
    setState(() {
      _results[format] = result;
      _busy = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final engine = _engine;
    return Scaffold(
      appBar: AppBar(title: Text('${widget.config.displayName} 广告测试')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          if (_initError case final error?) ...[
            Text('SDK 初始化失败：$error'),
            const SizedBox(height: 12),
            FilledButton(
              onPressed: () => unawaited(_initialize()),
              child: const Text('重试初始化'),
            ),
          ] else if (engine == null)
            const Center(child: CircularProgressIndicator())
          else
            for (final format in testFormats(widget.config))
              _formatCard(context, engine, format),
        ],
      ),
    );
  }

  Widget _formatCard(
    BuildContext context,
    AdPlugin engine,
    TestAdFormat format,
  ) {
    final event = _events[format.name];
    final preview = _previews[format];
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(format.label, style: Theme.of(context).textTheme.titleMedium),
            SelectableText(format.unitId(widget.config)),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              children: [
                OutlinedButton(
                  onPressed: _busy == null
                      ? () => _run(format, show: false)
                      : null,
                  child: const Text('加载'),
                ),
                FilledButton(
                  onPressed: _busy == null && preview == null
                      ? () => _run(format, show: true)
                      : null,
                  child: const Text('展示'),
                ),
              ],
            ),
            if (_results[format] case final result?) Text(result),
            if (event != null)
              Text(
                [
                  event.eventType?.name,
                  event.network,
                  if (event.rewardAmount != null)
                    '奖励 ${event.rewardAmount} ${event.rewardLabel ?? ''}'
                        .trim(),
                  event.errorReason,
                ].nonNulls.join(' · '),
              ),
            if (preview != null)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: KeyedSubtree(
                  key: ObjectKey(preview),
                  child: format.isNative
                      ? engine.nativeWidget(preview)
                      : Center(child: engine.bannerWidget(preview)),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
