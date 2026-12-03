import 'package:flutter/widgets.dart';
import 'package:secmtp_sdk/at_index.dart';

import 'ad_callbacks.dart';

/// 渲染 TopOn 横幅广告组件。
class TopOnBannerView extends StatelessWidget {
  /// 创建横幅视图。
  const TopOnBannerView({super.key, required this.handle});

  /// 横幅广告句柄。
  final TopOnBannerHandle handle;

  @override
  Widget build(BuildContext context) {
    final width = handle.size['width'];
    final height = handle.size['height'];
    return SizedBox(
      width: width is num ? width.toDouble() : null,
      height: height is num ? height.toDouble() : null,
      child: PlatformBannerWidget(handle.placementId, sceneID: handle.sceneId),
    );
  }
}

/// 渲染 TopOn 原生信息流广告组件。
class TopOnNativeView extends StatelessWidget {
  /// 创建原生广告视图。
  const TopOnNativeView({
    super.key,
    required this.handle,
    this.height = 280,
    this.expand = false,
  });

  /// 原生广告句柄。
  final TopOnNativeHandle handle;

  /// 固定高度。
  final double height;

  /// 是否铺满父容器。
  final bool expand;

  @override
  Widget build(BuildContext context) {
    final view = PlatformNativeWidget(
      handle.placementId,
      handle.extraMap,
      sceneID: handle.sceneId,
      isAdaptiveHeight: handle.isAdaptiveHeight,
    );

    if (expand) return SizedBox.expand(child: view);
    return SizedBox(width: double.infinity, height: height, child: view);
  }
}
