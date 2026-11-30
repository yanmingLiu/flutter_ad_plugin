#import "PAGMediationBridge.h"

@implementation PAGMediationBridge

+ (void)configure:(PAGConfig *)config
            appID:(NSString *)appID
         debugLog:(BOOL)debugLog
    childDirected:(nullable NSNumber *)childDirected
      gdprConsent:(nullable NSNumber *)gdprConsent
        doNotSell:(nullable NSNumber *)doNotSell
        paConsent:(nullable NSNumber *)paConsent {
  config.appID = appID;
  config.debugLog = debugLog;
  if (childDirected != nil) {
    config.childDirected = (PAGChildDirectedType)childDirected.integerValue;
  }
  if (gdprConsent != nil) {
    config.GDPRConsent = (PAGGDPRConsentType)gdprConsent.integerValue;
  }
  if (doNotSell != nil) {
    config.doNotSell = (PAGDoNotSellType)doNotSell.integerValue;
  }
  if (paConsent != nil) {
    config.PAConsent = (PAGPAConsentType)paConsent.integerValue;
  }
}

+ (void)startWithMediationConfig:(PAGConfig *)config
               completionHandler:(void (^)(NSDictionary * _Nullable info, NSError * _Nullable error))completionHandler {
  [PAGSdk startWithMediationConfig:config completionHandler:completionHandler];
}

+ (NSString *)sdkVersion {
  return PAGSdk.SDKVersion ?: @"";
}

+ (NSString *)mediationVersion {
  return PAGSdk.mediationVersion ?: @"";
}

+ (BOOL)isMediationWorkable {
  return [PAGSdk isMediationWorkable];
}

+ (BOOL)isAdReady:(id)ad {
  if (!ad) {
    return NO;
  }
  if ([ad isKindOfClass:[PAGLAppOpenAd class]]) {
    return [(PAGLAppOpenAd *)ad isReady];
  }
  if ([ad isKindOfClass:[PAGLInterstitialAd class]]) {
    return [(PAGLInterstitialAd *)ad isReady];
  }
  if ([ad isKindOfClass:[PAGRewardedAd class]]) {
    return [(PAGRewardedAd *)ad isReady];
  }
  if ([ad conformsToProtocol:@protocol(PAGMediationAdProtocol)] ||
      [ad respondsToSelector:@selector(isReady)]) {
    return [(id<PAGMediationAdProtocol>)ad isReady];
  }
  return NO;
}

+ (BOOL)presentAd:(id)ad fromViewController:(UIViewController *)viewController {
  if (!ad || !viewController) {
    return NO;
  }
  if ([ad isKindOfClass:[PAGLAppOpenAd class]]) {
    [(PAGLAppOpenAd *)ad presentFromRootViewController:viewController extraInfo:nil];
    return YES;
  }
  if ([ad isKindOfClass:[PAGLInterstitialAd class]]) {
    [(PAGLInterstitialAd *)ad presentFromRootViewController:viewController extraInfo:nil];
    return YES;
  }
  if ([ad isKindOfClass:[PAGRewardedAd class]]) {
    [(PAGRewardedAd *)ad presentFromRootViewController:viewController extraInfo:nil];
    return YES;
  }
  return NO;
}

+ (nullable PAGAdEcpmInfo *)winEcpmForAd:(id)ad {
  if (!ad) {
    return nil;
  }
  // Some Pangle mediation ad classes expose getPAGRevenuePaid via category
  // without advertising PAGMediationAdProtocol at runtime.
  PAGRevenuePaid *paid = nil;
  if ([ad isKindOfClass:[PAGLAppOpenAd class]]) {
    paid = [(PAGLAppOpenAd *)ad getPAGRevenuePaid];
  } else if ([ad isKindOfClass:[PAGLInterstitialAd class]]) {
    paid = [(PAGLInterstitialAd *)ad getPAGRevenuePaid];
  } else if ([ad isKindOfClass:[PAGRewardedAd class]]) {
    paid = [(PAGRewardedAd *)ad getPAGRevenuePaid];
  } else if ([ad conformsToProtocol:@protocol(PAGMediationAdProtocol)] ||
             [ad respondsToSelector:@selector(getPAGRevenuePaid)]) {
    paid = [(id<PAGMediationAdProtocol>)ad getPAGRevenuePaid];
  }
  if (!paid || ![paid respondsToSelector:@selector(getWinEcpm)]) {
    return nil;
  }
  return [paid getWinEcpm];
}

+ (NSDictionary<NSString *, id> *)dictionaryFromEcpmInfo:(nullable PAGAdEcpmInfo *)info {
  if (!info) {
    return @{};
  }
  NSMutableDictionary<NSString *, id> *payload = [NSMutableDictionary dictionary];
  if (info.adnName.length > 0) {
    payload[@"network"] = info.adnName;
  }
  if (info.revenue.length > 0) {
    payload[@"revenue"] = info.revenue;
  }
  if (info.currency.length > 0) {
    payload[@"currency"] = info.currency;
  }
  return [payload copy];
}

+ (NSDictionary<NSString *, id> *)startVisualDebug {
  Class visualDebugClass = NSClassFromString(@"PAGMVisualDebug");
  SEL startSelector = NSSelectorFromString(@"startVisualDebug");
  if (!visualDebugClass || ![visualDebugClass respondsToSelector:startSelector]) {
    return @{
      @"supported" : @NO,
      @"message" : @"PAGMVisualDebug not linked"
    };
  }
  BOOL started = ((BOOL (*)(id, SEL))[visualDebugClass methodForSelector:startSelector])(
      visualDebugClass, startSelector);
  if (started) {
    return @{@"supported" : @YES};
  }
  return @{
    @"supported" : @YES,
    @"message" : @"PAGMVisualDebug.startVisualDebug returned false"
  };
}

@end
