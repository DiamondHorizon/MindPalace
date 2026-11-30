require 'xcodeproj'

project_path = 'ios/Runner.xcodeproj'
project = Xcodeproj::Project.open(project_path)

watch_target = project.targets.find { |t| t.name == 'WaypointWatch' }

if watch_target.nil?
  puts "Adding WaypointWatch target programmatically..."
  watch_target = project.new_target(:application, 'WaypointWatch', :watchos, '10.0')
  watch_target.product_type = 'com.apple.product-type.application.watchapp2'

  runner_target = project.targets.find { |t| t.name == 'Runner' }
  if runner_target
    runner_target.add_dependency(watch_target)
    
    # Ensure proper target attributes are set on the main project for companion binding
    attributes = project.root_object.attributes['TargetAttributes'] ||= {}
    attributes[runner_target.uuid] = { 'LastSwiftUpdateCheck' => '1500' }
    attributes[watch_target.uuid] = {
      'CreatedOnToolsVersion' => '15.0',
      'DevelopmentTeam' => '',
      'ProvisioningStyle' => 'Automatic'
    }
  end
else
  puts "Refreshing WaypointWatch target configuration and build phases..."
  watch_target.source_build_phase.files.to_a.each do |file|
    watch_target.source_build_phase.remove_file_reference(file.file_ref)
  end
end

watch_target.product_type = 'com.apple.product-type.application.watchapp2'

watch_target.build_configurations.each do |config|
  config.build_settings['PRODUCT_NAME'] = 'WaypointWatch'
  config.build_settings['PRODUCT_BUNDLE_IDENTIFIER'] = 'com.example.mindpalace.watchkitapp'
  config.build_settings['INFOPLIST_FILE'] = 'WaypointWatch/Info.plist'
  config.build_settings['WATCHOS_DEPLOYMENT_TARGET'] = '10.0'
  config.build_settings['TARGETED_DEVICE_FAMILY'] = '4'
  config.build_settings['SWIFT_VERSION'] = '5.0'
  config.build_settings['CODE_SIGN_STYLE'] = 'Automatic'
  config.build_settings['SUPPORTED_PLATFORMS'] = 'watchos watchsimulator'
  config.build_settings['SDKROOT'] = 'watchos'
  config.build_settings['SKIP_INSTALL'] = 'YES'
  config.build_settings['ARCHS'] = 'arm64'
  config.build_settings['ONLY_ACTIVE_ARCH'] = 'NO'
  config.build_settings['APP_INTENTS_ENABLE_METADATA_EXTRACTION'] = 'NO'
  config.build_settings['CLANG_WARN_STRICT_PROTOTYPES'] = 'NO'
  config.build_settings['SWIFT_TREAT_WARNINGS_AS_ERRORS'] = 'NO'
end

watch_group = project.main_group.find_subpath('WaypointWatch', true)
watch_group.set_source_tree('<group>')
watch_group.files.to_a.each { |f| f.remove_from_project }

added_files = Set.new
Dir.glob('ios/WaypointWatch/**/*').each do |file_path|
  next if File.directory?(file_path)
  relative_path = file_path.sub(/^ios\//, '')
  next if added_files.include?(relative_path)
  
  added_files.add(relative_path)
  file_ref = watch_group.new_file(relative_path)
  
  if file_path.end_with?('.swift')
    watch_target.source_build_phase.add_file_reference(file_ref)
  end
end

project.save
puts "Successfully configured watchapp2 target for WaypointWatch!"
