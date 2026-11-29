require 'xcodeproj'

project_path = 'ios/Runner.xcodeproj'
project = Xcodeproj::Project.open(project_path)

unless project.targets.any? { |t| t.name == 'WaypointWatch' }
  puts "Adding WaypointWatch target programmatically..."
  
  # Create watchOS application target
  watch_target = project.new_target(:application, 'WaypointWatch', :watchos, '10.0')
  
  # Configure watch build settings correctly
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
    
    # Disable strict pointer ownership checks that break mobile_scanner compilation
    config.build_settings['CLANG_WARN_STRICT_PROTOTYPES'] = 'NO'
    config.build_settings['SWIFT_TREAT_WARNINGS_AS_ERRORS'] = 'NO'
  end

  # Create group relative correctly from ios/ folder
  watch_group = project.main_group.find_subpath('WaypointWatch', true)
  watch_group.set_source_tree('<group>')
  
  # Scan files from the correct relative path: ios/WaypointWatch
  Dir.glob('ios/WaypointWatch/**/*').each do |file_path|
    next if File.directory?(file_path)
    # Strip 'ios/' prefix so xcodeproj references relative to project correctly
    relative_path = file_path.sub(/^ios\//, '')
    file_ref = watch_group.new_file(relative_path)
    
    if file_path.end_with?('.swift')
      watch_target.source_build_phase.add_file_reference(file_ref)
    end
  end

  # Link target dependency and safely embed watch content into Runner without creating cycles
  runner_target = project.targets.find { |t| t.name == 'Runner' }
  if runner_target
    runner_target.add_dependency(watch_target)
    
    unless runner_target.copy_files_build_phases.any? { |p| p.name == 'Embed Watch Content' }
      embed_phase = runner_target.new_copy_files_build_phase('Embed Watch Content')
      embed_phase.dst_subfolder_spec = '16'
      embed_phase.dst_path = '$(CONTENTS_FOLDER_PATH)/Watch'
      
      build_file = embed_phase.add_file_reference(watch_target.product_reference)
      build_file.settings = { 'ATTRIBUTES' => ['RemoveHeadersOnCopy'] }
    end
  end

  project.save
  puts "Successfully updated project.pbxproj with fixed watchOS paths and safe embedding!"
else
  puts "WaypointWatch target already exists."
end
