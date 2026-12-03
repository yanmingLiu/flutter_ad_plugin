Pod::Spec.new do |s|
  s.name             = 'CloudXPangleAdapter'
  s.version          = '8.3.0.9.0'
  s.summary          = 'CloudX Pangle adapter (reuses Ads-Global-M instead of Ads-Global).'
  s.homepage         = 'https://cloudx.io'
  s.license          = { :type => 'Commercial' }
  s.author           = { 'CloudX' => 'sdk@cloudx.io' }
  s.source           = {
    :git => 'https://github.com/cloudx-io/cloudx-ios.git',
    :tag => 'adapter-pangle/8.3.0.9.0',
  }
  s.ios.deployment_target = '13.0'
  s.swift_versions   = ['5.0', '5.1', '5.2', '5.3', '5.4', '5.5', '5.6', '5.7', '5.8', '5.9', '6.0', '6.1', '6.2']
  s.static_framework = true
  s.vendored_frameworks = 'adapter-pangle/CloudXPangleAdapter.xcframework'
  s.frameworks       = [
    'AVFoundation', 'AdSupport', 'AudioToolbox', 'CFNetwork', 'CoreGraphics',
    'CoreMedia', 'Foundation', 'StoreKit', 'SystemConfiguration', 'UIKit', 'WebKit',
  ]
  s.dependency 'CloudXCore', '>= 3.5.0'
  s.dependency 'Ads-Global-M'
end
