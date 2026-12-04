Pod::Spec.new do |s|
  s.name             = 'AppLovinMediationByteDanceAdapter'
  s.version          = '8.4.0.9.0'
  s.summary          = 'ByteDance adapter used for mediation with the AppLovin MAX SDK (reuses Ads-Global-M instead of Ads-Global).'
  s.homepage         = 'https://github.com/CocoaPods/Specs/search?o=desc&q=AppLovinMediationByteDanceAdapter&s=indexed'
  s.license          = { :type => 'Commercial License', :text => 'Copyright 2025 AppLovin Corp. All rights reserved.' }
  s.author           = 'AppLovin Corporation'
  s.source           = {
    :http => 'https://artifacts.applovin.com/ios/com/applovin/mediation/bytedance-adapter/AppLovinMediationByteDanceAdapter-8.4.0.9.0.zip',
    :type => 'zip',
  }
  s.ios.deployment_target = '12.0'
  s.swift_version    = '5.0'
  s.static_framework = true
  s.vendored_frameworks = 'AppLovinMediationByteDanceAdapter-8.4.0.9.0/AppLovinMediationByteDanceAdapter.xcframework'
  s.pod_target_xcconfig = { 'OTHER_LDFLAGS' => '-ObjC' }
  s.dependency 'AppLovinSDK', '>= 13.0.0'
  s.dependency 'Ads-Global-M'
end
