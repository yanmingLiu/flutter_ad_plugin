Pod::Spec.new do |s|
  s.name = 'flutter_ad_topon'
  s.version = '0.4.0'
  s.summary = 'TopOn native Core and debugger integration.'
  s.homepage = 'https://github.com/yanmingLiu/flutter_ad_plugin'
  s.license = { :type => 'MIT' }
  s.author = { 'flutter_ad_plugin' => 'dev@example.com' }
  s.source = { :path => '.' }
  s.source_files = 'Classes/**/*'
  s.platform = :ios, '15.0'
  s.static_framework = true
  s.swift_version = '5.0'
  s.dependency 'Flutter'
  s.dependency 'TPNiOS', '6.5.82'
  if ENV['ENABLE_TOPON_DEBUG_UI'] == '1'
    s.dependency 'TPNDebugUISDK', '1.0.8'
  end
  s.pod_target_xcconfig = {
    'DEFINES_MODULE' => 'YES',
  }
end
