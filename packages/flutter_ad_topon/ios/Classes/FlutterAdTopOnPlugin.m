#import "FlutterAdTopOnPlugin.h"

#import <AppTrackingTransparency/AppTrackingTransparency.h>
#import <UIKit/UIKit.h>

@implementation FlutterAdTopOnPlugin

+ (void)registerWithRegistrar:(NSObject<FlutterPluginRegistrar> *)registrar {
  FlutterMethodChannel *channel =
      [FlutterMethodChannel methodChannelWithName:@"flutter_ad_topon/debugger"
                                  binaryMessenger:registrar.messenger];
  [registrar addMethodCallDelegate:[[self alloc] init] channel:channel];
}

- (void)handleMethodCall:(FlutterMethodCall *)call result:(FlutterResult)result {
  if (![call.method isEqualToString:@"open"]) {
    result(FlutterMethodNotImplemented);
    return;
  }

  NSString *key = call.arguments;
  if (![key isKindOfClass:NSString.class] || key.length == 0) {
    result([FlutterError errorWithCode:@"MISSING_DEBUG_KEY"
                               message:@"TopOn SDK Debug Key is required" details:nil]);
    return;
  }

  Class debuggerClass = NSClassFromString(@"ATDebuggerAPI");
  id debugger = [debuggerClass performSelector:@selector(sharedInstance)];
  SEL selector = NSSelectorFromString(@"showDebuggerInViewController:showType:debugkey:");
  if (![debugger respondsToSelector:selector]) {
    result([FlutterError errorWithCode:@"DEBUGGER_UNAVAILABLE"
                               message:@"Run pod install with ENABLE_TOPON_DEBUG_UI=1" details:nil]);
    return;
  }

  void (^present)(void) = ^{
    UIViewController *presenter = [self activePresenter];
    if (!presenter) {
      result([FlutterError errorWithCode:@"PRESENTER_UNAVAILABLE"
                                 message:@"No active iOS presenter" details:nil]);
      return;
    }

    NSInteger showType = 1; // ATShowDebugUIPresent
    NSInvocation *invocation =
        [NSInvocation invocationWithMethodSignature:[debugger methodSignatureForSelector:selector]];
    invocation.target = debugger;
    invocation.selector = selector;
    [invocation setArgument:&presenter atIndex:2];
    [invocation setArgument:&showType atIndex:3];
    [invocation setArgument:&key atIndex:4];
    [invocation invoke];
    result(nil);
  };

  NSString *usage = [NSBundle.mainBundle objectForInfoDictionaryKey:@"NSUserTrackingUsageDescription"];
  if (usage.length > 0 && ATTrackingManager.trackingAuthorizationStatus ==
                              ATTrackingManagerAuthorizationStatusNotDetermined) {
    [ATTrackingManager requestTrackingAuthorizationWithCompletionHandler:^(ATTrackingManagerAuthorizationStatus status) {
      dispatch_async(dispatch_get_main_queue(), present);
    }];
  } else {
    present();
  }
}

- (UIViewController *)activePresenter {
  for (UIScene *scene in UIApplication.sharedApplication.connectedScenes) {
    if (scene.activationState != UISceneActivationStateForegroundActive ||
        ![scene isKindOfClass:UIWindowScene.class]) {
      continue;
    }
    UIViewController *presenter = ((UIWindowScene *)scene).keyWindow.rootViewController;
    if (!presenter) continue;
    while (presenter.presentedViewController) {
      presenter = presenter.presentedViewController;
    }
    return presenter;
  }
  return nil;
}

@end
