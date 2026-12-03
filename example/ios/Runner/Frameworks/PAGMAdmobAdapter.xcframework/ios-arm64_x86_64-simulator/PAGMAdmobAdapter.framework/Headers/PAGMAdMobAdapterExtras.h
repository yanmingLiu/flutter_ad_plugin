//
//  PAGMAdMobAdapterExtras.h
//  PAGMAdapters
//
//  Created by bytedance on 2023/5/15.
//

#import <Foundation/Foundation.h>
#import <GoogleMobileAds/GoogleMobileAds.h>
#import <PAGAdSDK/PAGMAdNetworkExtras.h>

NS_ASSUME_NONNULL_BEGIN

@interface PAGMAdMobAdapterExtras : NSObject<PAGMAdNetworkExtras>

///Only native AD is valid
///Indicates whether videos should start muted. By default this property value is YES.
@property (nonatomic, assign) BOOL nativeAdStartMute __attribute__((deprecated("Please use -[PAGRequest setMute:] instead")));

///Only native AD is valid
/// Indicates preferred location of AdChoices icon. Default is GADAdChoicesPositionTopRightCorner.
@property (nonatomic, assign) GADAdChoicesPosition nativeAdPreferredAdChoicesPosition;

///Only native AD is valid
/// Image and video aspect ratios. Defaults to GADMediaAspectRatioUnknown. Portrait, landscape, and
/// square aspect ratios are returned when this property is GADMediaAspectRatioUnknown or
/// GADMediaAspectRatioAny.
@property(nonatomic, assign) GADMediaAspectRatio nativeAdMediaAspectRatio;

/// Identifiers corresponding to test devices which will always request test ads.
/// The test device identifier for the current device is logged to the console when the first
/// ad request is made.
@property(nonatomic, copy, nullable) NSArray<NSString *> *testDeviceIdentifiers;

@end

NS_ASSUME_NONNULL_END
