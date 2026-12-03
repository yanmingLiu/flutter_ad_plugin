//
//  ATPangleConfigure.h
//  AnyThinkPangleAdapter
//
//  Created by Ben on 2022/6/13.
//  Copyright © 2022 AnyThink. All rights reserved.
//

#import <Foundation/Foundation.h>
#import <AnyThinkSDK/ATNetwokBaseConfigure.h>

NS_ASSUME_NONNULL_BEGIN


typedef NS_ENUM(NSInteger, ATPAGPAConsentType) {
    ATPAGPAConsentTypeConsent     =  0,   ///< User has granted the consent
    ATPAGPAConsentTypeNoConsent   =  1,   ///< User doesn't grant consent
};


@interface ATPangleConfigure : ATNetwokBaseConfigure

@property (nonatomic,strong,readonly) NSString *appid;

/// init network
/// @param appid appid
- (instancetype)initWithAppid:(NSString *)appid;

+ (void)setPAGPAConsentType:(ATPAGPAConsentType)consentType;

@end

NS_ASSUME_NONNULL_END
