# secmtp_sdk 1.0.18 imports AnyThinkSDK without declaring TPNiOS.
# Remove this helper once the upstream podspec declares that dependency.
def flutter_ad_topon_configure_secmtp_sdk(installer)
  targets = installer.pods_project.targets
  wrapper = targets.find { |target| target.name == 'secmtp_sdk' }
  core = targets.find { |target| target.name == 'TPNiOS' }
  return unless wrapper && core

  wrapper.add_dependency(core) unless wrapper.dependencies.any? { |dependency| dependency.target == core }
  wrapper.build_configurations.each do |config|
    paths = Array(config.build_settings['FRAMEWORK_SEARCH_PATHS'] || '$(inherited)')
    config.build_settings['FRAMEWORK_SEARCH_PATHS'] =
      paths | ['${PODS_XCFRAMEWORKS_BUILD_DIR}/TPNiOS/TPNSDK']
  end
end
