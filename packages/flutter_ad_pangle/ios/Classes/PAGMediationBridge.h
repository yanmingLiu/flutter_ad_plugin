#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>

#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wincomplete-umbrella"
#import <PAGAdSDK/PAGAdSDK.h>
#import <PAGAdSDK/PAGSdk+PAGMediation.h>
#import <PAGAdSDK/PAGConfig+PAGMediationSetting.h>
#import <PAGAdSDK/PAGRequest+PAGMediation.h>
#import <PAGAdSDK/PAGLAppOpenAd+PAGMediation.h>
#import <PAGAdSDK/PAGLInterstitialAd+PAGMediation.h>
#import <PAGAdSDK/PAGRewardedAd+PAGMediation.h>
#import <PAGAdSDK/PAGMediationAdProtocol.h>
#import <PAGAdSDK/PAGRevenuePaid.h>
#import <PAGAdSDK/PAGAdEcpmInfo.h>
#pragma clang diagnostic pop

NS_ASSUME_NONNULL_BEGIN

/// Objective-C bridge exposing PAGAdSDK mediation categories and safe runtime helpers to Swift.
@interface PAGMediationBridge : NSObject

+ (void)configure:(PAGConfig *)config
            appID:(NSString *)appID
         debugLog:(BOOL)debugLog
    childDirected:(nullable NSNumber *)childDirected
      gdprConsent:(nullable NSNumber *)gdprConsent
        doNotSell:(nullable NSNumber *)doNotSell
        paConsent:(nullable NSNumber *)paConsent;

+ (void)startWithMediationConfig:(PAGConfig *)config
               completionHandler:(void (^)(NSDictionary * _Nullable info, NSError * _Nullable error))completionHandler;

+ (NSString *)sdkVersion;
+ (NSString *)mediationVersion;
+ (BOOL)isMediationWorkable;

+ (BOOL)isAdReady:(id)ad;
+ (BOOL)presentAd:(id)ad fromViewController:(UIViewController *)viewController;

+ (nullable PAGAdEcpmInfo *)winEcpmForAd:(id)ad;
+ (NSDictionary<NSString *, id> *)dictionaryFromEcpmInfo:(nullable PAGAdEcpmInfo *)info;

+ (NSDictionary<NSString *, id> *)startVisualDebug;

@end

NS_ASSUME_NONNULL_END
