Pod::Spec.new do |s|
  s.name             = 'TPNMediationApplovinAdapter'
  s.version          = '13.6.4.2.1'
  s.summary          = 'TopOn AppLovin adapter (relaxed AppLovinSDK constraint to share 13.6.3 with applovin_max).'
  s.homepage         = 'https://github.com/CocoaPods/Specs/search?o=desc&q=TPNMediationApplovinAdapter&s=indexed'
  s.license          = { :type => 'MIT' }
  s.author           = { 'topon' => 'mctech@toponad.com' }
  s.source           = {
    :http => 'https://topon-sdk-release.oss-accelerate.aliyuncs.com/TPN_Release/iosnetwork_2/AnyThinkApplovinAdapter/13.6.4.2.1/AnyThinkApplovinAdapter-13.6.4.2.1.zip',
    :type => 'zip',
  }
  s.ios.deployment_target = '12.0'
  s.static_framework = true
  s.vendored_frameworks = 'AnyThinkApplovinAdapter-13.6.4.2.1/AnyThinkApplovinAdapter.xcframework'
  s.pod_target_xcconfig = { 'OTHER_LDFLAGS' => '-ObjC' }
  s.dependency 'TPNiOS', '>= 6.5.60'
  s.dependency 'AppLovinSDK', '>= 13.6.0'
end
