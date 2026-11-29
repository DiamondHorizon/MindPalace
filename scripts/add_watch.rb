require 'xcodeproj'

project_path = 'ios/Runner.xcodeproj'
project = Xcodeproj::Project.open(project_path)

unless project.targets.any? { |t| t.name == 'WaypointWatch' }
  puts "Adding WaypointWatch target programmatically..."
  
  # Create the watchOS application target
  watch_target = project.new_target(:application, 'WaypointWatch', :watchos, '10.0')
  
  # Configure build settings explicitly
  watch_target.build_configurations.each do |config|
    config.build_settings['PRODUCT_NAME'] = 'WaypointWatch'
    config.build_settings['PRODUCT_BUNDLE_IDENTIFIER'] = 'com.example.mindpalace.watchkitapp'
    config.build_settings['INFOPLIST_FILE'] = 'WaypointWatch/Info.plist'
    config.build_settings['WATCHOS_DEPLOYMENT_TARGET'] = '10.0'
    config.build_settings['TARGETED_DEVICE_FAMILY'] = '4'
    config.build_settings['SWIFT_VERSION'] = '5.0'
    config.build_settings['CODE_SIGN_STYLE'] = 'Automatic'
  end

  # Find or create the WaypointWatch group and add files
  watch_group = project.main_group.find_subpath('WaypointWatch', true)
  watch_group.set_source_tree('<group>')
  
  # Add Swift files and Info.plist
  Dir.glob('ios/WaypointWatch/**/*').each do |file_path|
    next if File.directory?(file_path)
    file_ref = watch_group.new_file(file_path)
    if file_path.end_with?('.swift')
      watch_target.source_build_phase.add_file_reference(file_ref)
    end
  end

  # Link target dependency and embed watch content build phase to Runner
  runner_target = project.targets.find { |t| t.name == 'Runner' }
  if runner_target
    runner_target.add_dependency(watch_target)
    
    # Add Embed Watch Content build phase so Xcode packages the watch app into Runner.app/Watch
    embed_phase = runner_target.new_copy_files_build_phase('Embed Watch Content')
    embed_phase.dst_subfolder_spec = '16' # Products directory / Watch
    embed_phase.dst_path = '$(CONTENTS_FOLDER_PATH)/Watch'
    
    build_file = embed_phase.add_file_reference(watch_target.product_reference)
    build_file.settings = { 'ATTRIBUTES' => ['RemoveHeadersOnCopy'] }
  end

  project.save
  puts "Successfully updated project.pbxproj with watchOS target and embedding phase!"
else
  puts "WaypointWatch target already exists."
end