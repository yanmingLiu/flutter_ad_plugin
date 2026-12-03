import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_ad_admob/flutter_ad_admob.dart' show AdmobConsent;

import 'demo_platforms.dart';
import 'platform_ad_test_page.dart';
import 'platform_test_config.dart';

class DemoMenuPage extends StatefulWidget {
  const DemoMenuPage({
    super.key,
    required this.platforms,
    required this.businessPage,
    this.consent,
  });

  final DemoPlatforms platforms;
  final WidgetBuilder businessPage;
  final AdmobConsent? consent;

  @override
  State<DemoMenuPage> createState() => _DemoMenuPageState();
}

class _DemoMenuPageState extends State<DemoMenuPage> {
  AdTestPlatform? _openingDebugger;
  bool _runningConsentAction = false;

  @override
  void initState() {
    super.initState();
    if (widget.consent case final consent?) {
      unawaited(_syncPrivacyOptionsRequirement(consent));
    }
  }

  Future<void> _syncPrivacyOptionsRequirement(AdmobConsent consent) async {
    try {
      await consent.isPrivacyOptionsRequired();
    } catch (_) {
      // 忽略无原生插件环境下的查询异常。
    }
  }

  void _message(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _openDebugger(PlatformTestConfig config) async {
    if (_openingDebugger != null) return;
    final missing = config.missingDebuggerValues;
    if (missing.isNotEmpty) {
      _message('请通过 --dart-define 配置 ${missing.join('、')}');
      return;
    }
    setState(() => _openingDebugger = config.platform);
    try {
      await widget.platforms.openDebugger(
        config.platform,
        onAdMobError: (error) => _message('Ad Inspector：$error'),
      );
    } catch (error) {
      _message('${config.displayName} 调试工具打开失败：$error');
    } finally {
      if (mounted) setState(() => _openingDebugger = null);
    }
  }

  void _openPlatformTest(PlatformTestConfig config) {
    final missing = config.missingTestValues;
    if (missing.isNotEmpty) {
      _message('请通过 --dart-define 配置 ${missing.join('、')}');
      return;
    }
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => PlatformAdTestPage(
          config: config,
          platforms: widget.platforms,
          consent: widget.consent,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(title: const Text('广告测试')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text('广告加载与展示', style: textTheme.titleMedium),
          Card(
            child: Column(
              children: [
                ListTile(
                  leading: const Icon(Icons.layers_outlined),
                  title: const Text('混合业务测试'),
                  subtitle: const Text(
                    'AdMob + MAX + TopOn + Pangle + CloudX · 全平台混合瀑布流',
                  ),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => Navigator.of(
                    context,
                  ).push(MaterialPageRoute(builder: widget.businessPage)),
                ),
                for (final source in AdTestPlatform.values)
                  _platformTestRow(platformTestConfig(source)),
              ],
            ),
          ),
          const SizedBox(height: 16),
          Text('平台调试工具', style: textTheme.titleMedium),
          Card(
            child: Column(
              children: [
                for (final source in AdTestPlatform.values)
                  _debuggerRow(platformTestConfig(source)),
              ],
            ),
          ),
          if (widget.consent case final consent?) ...[
            const SizedBox(height: 16),
            Text('隐私与合规（AdMob UMP）', style: textTheme.titleMedium),
            Card(
              child: Column(
                children: [
                  ListTile(
                    leading: const Icon(Icons.verified_user_outlined),
                    title: const Text('刷新 / 触发 UMP 同意'),
                    subtitle: const Text('执行状态同步并在需要时弹出 GDPR 表单'),
                    trailing: const Icon(Icons.chevron_right),
                    enabled: !_runningConsentAction,
                    onTap: () => _gatherConsent(consent),
                  ),
                  ValueListenableBuilder<bool>(
                    valueListenable: consent.privacyOptionsRequired,
                    builder: (context, required, _) {
                      if (!required) return const SizedBox.shrink();
                      return ListTile(
                        leading: const Icon(Icons.privacy_tip_outlined),
                        title: const Text('隐私设置（查看协议）'),
                        subtitle: const Text('打开 Google UMP 隐私选项重选表单'),
                        trailing: const Icon(Icons.chevron_right),
                        enabled: !_runningConsentAction,
                        onTap: () => _openPrivacyOptions(consent),
                      );
                    },
                  ),
                  ListTile(
                    leading: const Icon(Icons.restart_alt),
                    title: const Text('重置 UMP 状态（测试用）'),
                    subtitle: const Text('清除本地同意缓存以复测首次弹窗'),
                    trailing: const Icon(Icons.chevron_right),
                    enabled: !_runningConsentAction,
                    onTap: () => _resetConsent(consent),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Future<void> _gatherConsent(AdmobConsent consent) async {
    setState(() => _runningConsentAction = true);
    try {
      final result = await consent.gatherConsent();
      _message(
        'UMP 同步完成：canRequestAds=${result.canRequestAds}，'
        'privacyOptionsRequired=${result.isPrivacyOptionsRequired}'
        '${result.error == null ? '' : '（${result.error!.message}）'}',
      );
    } finally {
      if (mounted) setState(() => _runningConsentAction = false);
    }
  }

  Future<void> _openPrivacyOptions(AdmobConsent consent) async {
    setState(() => _runningConsentAction = true);
    try {
      final error = await consent.showPrivacyOptionsForm();
      _message(error == null ? '隐私设置表单已关闭' : '隐私设置打开失败：${error.message}');
    } finally {
      if (mounted) setState(() => _runningConsentAction = false);
    }
  }

  Future<void> _resetConsent(AdmobConsent consent) async {
    setState(() => _runningConsentAction = true);
    try {
      await consent.reset();
      _message('已重置 UMP 本地同意状态');
    } finally {
      if (mounted) setState(() => _runningConsentAction = false);
    }
  }

  Widget _platformTestRow(PlatformTestConfig config) => ListTile(
    leading: const Icon(Icons.play_circle_outline),
    title: Text('${config.displayName} 广告测试'),
    trailing: const Icon(Icons.chevron_right),
    onTap: () => _openPlatformTest(config),
  );

  Widget _debuggerRow(PlatformTestConfig config) {
    final missing = config.missingDebuggerValues;
    final isOpening = _openingDebugger == config.platform;
    return ListTile(
      title: Text(config.displayName),
      subtitle: missing.isEmpty ? null : Text('待配置 ${missing.join('、')}'),
      trailing: OutlinedButton(
        onPressed: _openingDebugger == null
            ? () => _openDebugger(config)
            : null,
        child: Text(isOpening ? '正在打开…' : '打开 Debug UI'),
      ),
    );
  }
}
