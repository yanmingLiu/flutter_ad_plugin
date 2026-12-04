Pod::Spec.new do |s|
  s.name             = 'TPNMediationPangleAdapter'
  s.version          = '8.4.0.9.2.0'
  s.summary          = 'TPNPangleAdapter used for mediation with the TopOn SDK (reuses Ads-Global-M instead of Ads-Global).'
  s.homepage         = 'https://github.com/CocoaPods/Specs/search?o=desc&q=TPNPangleAdapter&s=indexed'
  s.license          = { :type => 'MIT' }
  s.author           = { 'topon' => 'mct-js@toponad.com' }
  s.source           = {
    :http => 'https://topon-sdk-release.oss-accelerate.aliyuncs.com/TPN_Release/iosnetwork_2/AnyThinkPangleAdapter/8.4.0.9.2.0/AnyThinkPangleAdapter-8.4.0.9.2.0.zip',
    :type => 'zip',
  }
  s.ios.deployment_target = '12.0'
  s.static_framework = true
  s.requires_arc     = true
  s.vendored_frameworks = 'AnyThinkPangleAdapter-8.4.0.9.2.0/AnyThinkPangleAdapter.xcframework'
  s.pod_target_xcconfig = { 'OTHER_LDFLAGS' => '-ObjC' }
  s.dependency 'TPNiOS', '>= 6.5.60'
  s.dependency 'Ads-Global-M'
end
