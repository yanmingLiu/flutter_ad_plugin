part of '../flutter_ad_topon.dart';

/// Renders a TopOn banner handle returned by the banner adapter.
class TopOnBannerView extends StatelessWidget {
  const TopOnBannerView({super.key, required this.handle});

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

/// Renders a TopOn native handle returned by the native adapter.
class TopOnNativeView extends StatelessWidget {
  const TopOnNativeView({
    super.key,
    required this.handle,
    this.height = 280,
    this.expand = false,
  });

  final TopOnNativeHandle handle;
  final double height;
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
