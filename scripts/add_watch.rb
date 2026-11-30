require 'xcodeproj'

project_path = 'ios/Runner.xcodeproj'
project = Xcodeproj::Project.open(project_path)

watch_target = project.targets.find { |t| t.name == 'WaypointWatch' }

if watch_target.nil?
  puts "Adding WaypointWatch target programmatically..."
  watch_target = project.new_target(:application, 'WaypointWatch', :watchos, '10.0')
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
    config.build_settings['SKIP_INSTALL'] = 'NO'
    config.build_settings['ARCHS'] = '$(ARCHS_STANDARD)'
    config.build_settings['EXCLUDED_ARCHS'] = 'arm64_32 i386 x86_64'
    config.build_settings['CONFIGURATION_BUILD_DIR'] = '$(BUILD_DIR)/$(CONFIGURATION)-watchos'
    config.build_settings['CLANG_WARN_STRICT_PROTOTYPES'] = 'NO'
    config.build_settings['SWIFT_TREAT_WARNINGS_AS_ERRORS'] = 'NO'
  end

  runner_target = project.targets.find { |t| t.name == 'Runner' }
  runner_target.add_dependency(watch_target) if runner_target
else
  # Clear existing products and build phase entries to prevent duplicate linking tasks
  watch_target.source_build_phase.files.to_a.each do |file|
    watch_target.source_build_phase.remove_file_reference(file.file_ref)
  end
  watch_target.product_reference&.remove_from_project
  watch_target.product_reference = project.products_group.new_file('WaypointWatch.app')
end

watch_group = project.main_group.find_subpath('WaypointWatch', true)
watch_group.set_source_tree('<group>')

# Clear old file references from the project group
watch_group.files.to_a.each { |f| f.remove_from_project }

# Add files cleanly with unique checks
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
puts "Successfully cleaned and deduplicated WaypointWatch product references!"
