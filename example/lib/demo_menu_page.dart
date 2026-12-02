import 'package:flutter/material.dart';

import 'demo_platforms.dart';
import 'platform_ad_test_page.dart';
import 'platform_test_config.dart';

class DemoMenuPage extends StatefulWidget {
  const DemoMenuPage({
    super.key,
    required this.platforms,
    required this.businessPage,
  });

  final DemoPlatforms platforms;
  final WidgetBuilder businessPage;

  @override
  State<DemoMenuPage> createState() => _DemoMenuPageState();
}

class _DemoMenuPageState extends State<DemoMenuPage> {
  AdTestPlatform? _openingDebugger;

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
        builder: (_) =>
            PlatformAdTestPage(config: config, platforms: widget.platforms),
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
                  subtitle: const Text('AdMob + Pangle · 开屏、瀑布流、业务广告位'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => Navigator.of(
                    context,
                  ).push(MaterialPageRoute(builder: widget.businessPage)),
                ),
                for (final source in [
                  AdTestPlatform.admob,
                  AdTestPlatform.pangle,
                  AdTestPlatform.topon,
                  AdTestPlatform.cloudx,
                ])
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
        ],
      ),
    );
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
