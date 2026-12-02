Pod::Spec.new do |s|
  s.name             = 'flutter_ad_pangle'
  s.version          = '0.3.1'
  s.summary          = 'Pangle Mediation (Ads-Global-M) adapter for flutter_ad_core.'
  s.description      = <<-DESC
iOS implementation of the Pangle Mediation (Ads-Global-M) adapter for flutter_ad_core.
                       DESC
  s.homepage         = 'https://github.com/flutter_ad_plugin'
  s.license          = { :type => 'MIT', :text => 'MIT License' }
  s.author           = { 'flutter_ad_plugin' => 'dev@example.com' }
  s.source           = { :path => '.' }
  s.source_files     = 'Classes/**/*'
  s.public_header_files = 'Classes/**/*.h'
  s.platform         = :ios, '15.0'
  s.static_framework = true
  s.swift_version    = '5.0'

  s.dependency 'Flutter'
  s.dependency 'Ads-Global-M', '8.5.6.2'
  if ENV['ENABLE_PANGLE_TEST_SUITE'] == '1'
    s.dependency 'Ads-Global-M/MTestSuite', '8.5.6.2'
  end

  s.pod_target_xcconfig = {
    'DEFINES_MODULE' => 'YES',
    'EXCLUDED_ARCHS[sdk=iphonesimulator*]' => 'i386',
    'OTHER_LDFLAGS' => '-ObjC',
    'CLANG_ALLOW_NON_MODULAR_INCLUDES_IN_FRAMEWORK_MODULES' => 'YES',
  }
end
