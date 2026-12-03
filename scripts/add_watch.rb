require 'xcodeproj'
require 'set'

project_path = 'ios/Runner.xcodeproj'
project = Xcodeproj::Project.open(project_path)

# Clean up existing targets if present
existing_app = project.targets.find { |t| t.name == 'WaypointWatch' }
existing_app.remove_from_project if existing_app

existing_ext = project.targets.find { |t| t.name == 'WaypointWatchExtension' }
existing_ext.remove_from_project if existing_ext

puts "Creating standalone SwiftUI watchOS target..."

# Create a clean standalone application target for watchOS
watch_target = project.new_target(:application, 'WaypointWatch', :watchos, '10.0')
watch_target.product_type = 'com.apple.product-type.application'

runner_target = project.targets.find { |t| t.name == 'Runner' }
if runner_target
  runner_target.dependencies.each do |dep|
    dep.remove_from_project if dep.target == watch_target
  end
  runner_target.add_dependency(watch_target)

  # Add native "Embed Watch Content" build phase to Runner so Xcode nests the watch app correctly
  embed_watch_phase = runner_target.new_copy_files_build_phase('Embed Watch Content')
  embed_watch_phase.symbol_dst_subfolder_spec = :products_directory
  embed_watch_phase.dst_path = '$(CONTENTS_FOLDER_PATH)/Watch'
  build_file = embed_watch_phase.add_file_reference(watch_target.product_reference)
  build_file.settings = { 'ATTRIBUTES' => ['RemoveHeadersOnCopy', 'CodeSignOnCopy'] }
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
  settings['ALWAYS_EMBED_SWIFT_STANDARD_LIBRARIES'] = 'YES'
end

# Populate file references for source files
watch_group = project.main_group.find_subpath('WaypointWatch', true)
watch_group.set_source_tree('<group>')
watch_group.files.to_a.each do |f|
  f.remove_from_project if f.path && f.path.include?('WaypointWatch')
end

Dir.glob('ios/WaypointWatch/**/*').each do |file_path|
  next if File.directory?(file_path)
  next if file_path.include?('ExtensionInfo.plist')
  
  relative_path = file_path.sub(/^ios\//, '')
  file_ref_item = watch_group.new_file(relative_path)

  if file_path.end_with?('.swift')
    watch_target.source_build_phase.add_file_reference(file_ref_item)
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
puts "Successfully configured standalone WaypointWatch target with Runner dependency."
