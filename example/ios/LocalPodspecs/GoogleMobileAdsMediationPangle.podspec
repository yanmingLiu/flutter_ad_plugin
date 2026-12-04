Pod::Spec.new do |s|
  s.name             = 'GoogleMobileAdsMediationPangle'
  s.version          = '8.4.0.8.0'
  s.summary          = 'Pangle adapter used for mediation with the Google Mobile Ads SDK (reuses Ads-Global-M instead of Ads-Global).'
  s.homepage         = 'https://developers.google.com/admob/ios/mediation/pangle'
  s.license          = { :type => 'Apache 2.0', :text => 'Copyright 2022 Google LLC' }
  s.author           = 'Google LLC'
  s.source           = {
    :http => 'https://dl.google.com/googleadmobadssdk/mediation/ios/pangle/PangleAdapter-8.4.0.8.0.zip',
  }
  s.ios.deployment_target = '13.0'
  s.swift_version    = '5.0'
  s.static_framework = true
  s.requires_arc     = true
  s.vendored_frameworks = 'PangleAdapter-8.4.0.8.0/PangleAdapter.xcframework'
  s.preserve_paths   = 'PangleAdapter-8.4.0.8.0/README.md'
  s.pod_target_xcconfig = { 'OTHER_LDFLAGS' => '-ObjC' }
  s.dependency 'Google-Mobile-Ads-SDK', '~> 13.6'
  s.dependency 'Ads-Global-M'
end
