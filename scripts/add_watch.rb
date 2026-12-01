require 'xcodeproj'
require 'set'

project_path = 'ios/Runner.xcodeproj'
project = Xcodeproj::Project.open(project_path)

existing = project.targets.find { |t| t.name == 'WaypointWatch' }
existing.remove_from_project if existing

puts "Creating clean standalone WaypointWatch target..."
watch_target = project.new_target(:application, 'WaypointWatch', :watchos, '10.0')
watch_target.product_type = 'com.apple.product-type.application.watchapp2'

# Ensure Runner does NOT depend on WaypointWatch during `flutter build ios`
runner_target = project.targets.find { |t| t.name == 'Runner' }
if runner_target
  runner_target.dependencies.each do |dep|
    dep.remove_from_project if dep.target == watch_target
  end
end

watch_target.build_configurations.each do |config|
  settings = config.build_settings
  settings['PRODUCT_NAME'] = 'WaypointWatch'
  settings['PRODUCT_BUNDLE_IDENTIFIER'] = 'com.example.mindpalace.watchkitapp'
  settings['INFOPLIST_FILE'] = 'WaypointWatch/Info.plist'
  settings['WATCHOS_DEPLOYMENT_TARGET'] = '10.0'
  settings['TARGETED_DEVICE_FAMILY'] = '4'
  settings['SWIFT_VERSION'] = '5.0'
  settings['CODE_SIGN_STYLE'] = 'Automatic'
  settings['SDKROOT'] = 'watchos'
  settings['SUPPORTED_PLATFORMS'] = 'watchos watchsimulator'
  settings['ARCHS'] = 'arm64'
  settings['ONLY_ACTIVE_ARCH'] = 'NO'
  settings['SKIP_INSTALL'] = 'NO'
  
  settings['DEPLOYMENT_POSTPROCESSING'] = 'NO'
  settings['STRIP_INSTALLED_PRODUCT'] = 'NO'
  
  settings['ALWAYS_EMBED_SWIFT_STANDARD_LIBRARIES'] = 'YES'
  settings['APP_INTENTS_ENABLE_METADATA_EXTRACTION'] = 'NO'
  settings['CLANG_WARN_STRICT_PROTOTYPES'] = 'NO'
  settings['SWIFT_TREAT_WARNINGS_AS_ERRORS'] = 'NO'
end

# CRITICAL: Remove any conflicting CopyFiles build phases that cause duplicate binary outputs
watch_target.build_phases.reject! do |phase|
  phase.is_a?(Xcodeproj::Project::Object::PBXCopyFilesBuildPhase)
end

watch_group = project.main_group.find_subpath('WaypointWatch', true)
watch_group.set_source_tree('<group>')
watch_group.files.to_a.each(&:remove_from_project)

Dir.glob('ios/WaypointWatch/**/*').each do |file_path|
  next if File.directory?(file_path)
  relative_path = file_path.sub(/^ios\//, '')
  file_ref = watch_group.new_file(relative_path)

  if file_path.end_with?('.swift')
    watch_target.source_build_phase.add_file_reference(file_ref)
  elsif file_path.end_with?('.xcassets')
    watch_target.resources_build_phase.add_file_reference(file_ref)
  end
end

project.save
puts "WaypointWatch target configured independently with clean build phases."
