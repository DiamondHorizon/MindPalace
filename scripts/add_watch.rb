require 'xcodeproj'
require 'set'

project_path = 'ios/Runner.xcodeproj'
project = Xcodeproj::Project.open(project_path)

# Clean up existing targets if present
existing_app = project.targets.find { |t| t.name == 'WaypointWatch' }
existing_app.remove_from_project if existing_app

existing_ext = project.targets.find { |t| t.name == 'WaypointWatchExtension' }
existing_ext.remove_from_project if existing_ext

puts "Creating WatchKit 2 container and extension targets..."

# 1. Create the Watch App container target using the correct watchapp2 product type
watch_target = project.new_target(:application, 'WaypointWatch', :watchos, '10.0')
watch_target.product_type = 'com.apple.product-type.application.watchapp2'

# 2. Create the WatchKit Extension target
ext_target = project.new_target(:watch2_extension, 'WaypointWatchExtension', :watchos, '10.0')
ext_target.product_type = 'com.apple.product-type.watchkit2-extension'

runner_target = project.targets.find { |t| t.name == 'Runner' }
if runner_target
  runner_target.dependencies.each do |dep|
    dep.remove_from_project if dep.target == watch_target
  end
end

# Configure Watch App Build Settings
watch_target.build_configurations.each do |config|
  settings = config.build_settings
  settings['PRODUCT_NAME'] = 'WaypointWatch'
  settings['PRODUCT_BUNDLE_IDENTIFIER'] = 'com.example.mindpalace.66WBCP86PJ.watchkitapp'
  settings['INFOPLIST_FILE'] = 'WaypointWatch/Info.plist'
  settings['WATCHOS_DEPLOYMENT_TARGET'] = '10.0'
  settings['TARGETED_DEVICE_FAMILY'] = '4'
  settings['SWIFT_VERSION'] = '5.0'
  settings['CODE_SIGN_STYLE'] = 'Automatic'
  settings['SDKROOT'] = 'watchos'
  settings['SUPPORTED_PLATFORMS'] = 'watchos watchsimulator'
  settings['ARCHS'] = 'arm64_32 arm64'
  settings['ONLY_ACTIVE_ARCH'] = 'NO'
  settings['SKIP_INSTALL'] = 'NO'
  # Ensure watch app container generates a stub executable binary
  settings['MACH_O_TYPE'] = 'mh_execute'
end

# Configure WatchKit Extension Build Settings
ext_target.build_configurations.each do |config|
  settings = config.build_settings
  settings['PRODUCT_NAME'] = 'WaypointWatchExtension'
  settings['PRODUCT_BUNDLE_IDENTIFIER'] = 'com.example.mindpalace.66WBCP86PJ.watchkitapp.watchkitextension'
  settings['INFOPLIST_FILE'] = 'WaypointWatch/ExtensionInfo.plist'
  settings['WATCHOS_DEPLOYMENT_TARGET'] = '10.0'
  settings['TARGETED_DEVICE_FAMILY'] = '4'
  settings['SWIFT_VERSION'] = '5.0'
  settings['CODE_SIGN_STYLE'] = 'Automatic'
  settings['SDKROOT'] = 'watchos'
  settings['SUPPORTED_PLATFORMS'] = 'watchos watchsimulator'
  settings['ARCHS'] = 'arm64_32 arm64'
  settings['ONLY_ACTIVE_ARCH'] = 'NO'
  settings['SKIP_INSTALL'] = 'NO'
  settings['ALWAYS_EMBED_SWIFT_STANDARD_LIBRARIES'] = 'YES'
end

# Establish target dependency so the extension builds before the app
watch_target.add_dependency(ext_target)

# Add a Copy Files build phase to embed the extension inside WaypointWatch.app/PlugIns/
embed_phase = watch_target.new_copy_files_build_phase('Embed App Extensions')
embed_phase.symbol_dst_subfolder_spec = :products_directory
embed_phase.dst_path = '$(CONTENTS_FOLDER_PATH)/PlugIns'
file_ref = ext_target.product_reference
build_file = embed_phase.add_file_reference(file_ref)
build_file.settings = { 'ATTRIBUTES' => ['RemoveHeadersOnCopy'] }

# Populate file references for source files
watch_group = project.main_group.find_subpath('WaypointWatch', true)
watch_group.set_source_tree('<group>')
watch_group.files.to_a.each do |f|
  f.remove_from_project if f.path && f.path.include?('WaypointWatch')
end

Dir.glob('ios/WaypointWatch/**/*').each do |file_path|
  next if File.directory?(file_path)
  relative_path = file_path.sub(/^ios\//, '')
  file_ref_item = watch_group.new_file(relative_path)

  if file_path.end_with?('.swift')
    ext_target.source_build_phase.add_file_reference(file_ref_item)
  elsif file_path.end_with?('.xcassets')
    watch_target.resources_build_phase.add_file_reference(file_ref_item)
  end
end

watch_target.product_reference.path = 'WaypointWatch.app'

# Create shared scheme for building
schemes_dir = Xcodeproj::XCScheme.shared_data_dir(project_path)
FileUtils.mkdir_p(schemes_dir)
scheme_path = File.join(schemes_dir, 'WaypointWatch.xcscheme')

unless File.exist?(scheme_path)
  scheme = Xcodeproj::XCScheme.new
  scheme.add_build_target(watch_target)
  scheme.save_as(project_path, 'WaypointWatch', true)
end

project.save
puts "Successfully configured Watch app container and extension targets with native embedding."
