part of '../flutter_ad_max.dart';

/// Renders a MAX banner or MREC handle returned by [MaxBannerAdapter].
class MaxBannerView extends StatelessWidget {
  const MaxBannerView({super.key, required this.handle});

  final MaxBannerHandle handle;

  @override
  Widget build(BuildContext context) {
    return MaxAdView(
      adUnitId: handle.adUnitId,
      adFormat: handle.adFormat,
      adViewId: handle.adViewId,
      placement: handle.placement,
      customData: handle.customData,
      extraParameters: handle.extraParameters,
      localExtraParameters: handle.localExtraParameters,
      isAutoRefreshEnabled: handle.autoRefresh,
      isAdaptiveBannerEnabled: handle.isAdaptive,
      width: handle.width,
      height: handle.height,
      listener: AdViewAdListener(
        onAdLoadedCallback: handle.emitLoaded,
        onAdLoadFailedCallback: (_, error) => handle.emitLoadFailed(error),
        onAdClickedCallback: handle.emitClicked,
        onAdRevenuePaidCallback: handle.emitPaid,
        onAdExpandedCallback: (_) {},
        onAdCollapsedCallback: (_) {},
      ),
    );
  }
}

/// Renders a MAX native ad handle.
///
/// MAX starts loading a native ad only after [MaxNativeAdView] is attached to
/// the widget tree. The handle is therefore prepared by the adapter first and
/// the real load state is reported by this widget's SDK listener.
class MaxNativeView extends StatefulWidget {
  const MaxNativeView({
    super.key,
    required this.handle,
    this.height = 280,
    this.expand = false,
  });

  final MaxNativeHandle handle;
  final double height;
  final bool expand;

  @override
  State<MaxNativeView> createState() => _MaxNativeViewState();
}

class _MaxNativeViewState extends State<MaxNativeView> {
  static const double _defaultMediaAspectRatio = 16 / 9;

  double _mediaAspectRatio = _defaultMediaAspectRatio;

  static double _normalizeAspectRatio(double? ratio) {
    if (ratio == null || !ratio.isFinite || ratio <= 0) {
      return _defaultMediaAspectRatio;
    }
    return ratio;
  }

  @override
  void didUpdateWidget(covariant MaxNativeView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.handle, widget.handle)) {
      _mediaAspectRatio = _defaultMediaAspectRatio;
    }
  }

  @override
  Widget build(BuildContext context) {
    final adView = MaxNativeAdView(
      adUnitId: widget.handle.adUnitId,
      controller: widget.handle.controller,
      placement: widget.handle.placement,
      customData: widget.handle.customData,
      extraParameters: widget.handle.extraParameters,
      localExtraParameters: widget.handle.localExtraParameters,
      width: double.infinity,
      height: double.infinity,
      listener: NativeAdListener(
        onAdLoadedCallback: (ad) {
          if (mounted) {
            setState(() {
              _mediaAspectRatio = _normalizeAspectRatio(
                ad.nativeAd?.mediaContentAspectRatio,
              );
            });
          }
          widget.handle.emitLoaded(ad);
        },
        onAdLoadFailedCallback: (_, error) =>
            widget.handle.emitLoadFailed(error),
        onAdClickedCallback: widget.handle.emitClicked,
        onAdRevenuePaidCallback: widget.handle.emitPaid,
      ),
      child: _MaxNativeAssetLayout(mediaAspectRatio: _mediaAspectRatio),
    );

    if (widget.expand) {
      return SizedBox.expand(child: adView);
    }
    return SizedBox(height: widget.height, child: adView);
  }
}

class _MaxNativeAssetLayout extends StatelessWidget {
  const _MaxNativeAssetLayout({required this.mediaAspectRatio});

  final double mediaAspectRatio;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              MaxNativeAdIconView(width: 48, height: 48),
              SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    MaxNativeAdTitleView(
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    SizedBox(height: 2),
                    MaxNativeAdAdvertiserView(
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 11),
                    ),
                    SizedBox(height: 4),
                    MaxNativeAdStarRatingView(size: 10),
                  ],
                ),
              ),
              SizedBox(width: 8),
              MaxNativeAdOptionsView(width: 20, height: 20),
            ],
          ),
          const SizedBox(height: 6),
          const MaxNativeAdBodyView(
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: 12),
          ),
          const SizedBox(height: 6),
          Expanded(
            child: Center(
              child: AspectRatio(
                aspectRatio: _MaxNativeViewState._normalizeAspectRatio(
                  mediaAspectRatio,
                ),
                child: const MaxNativeAdMediaView(),
              ),
            ),
          ),
          const SizedBox(height: 6),
          const SizedBox(
            width: double.infinity,
            child: MaxNativeAdCallToActionView(),
          ),
        ],
      ),
    );
  }
}
