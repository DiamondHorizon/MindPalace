require 'xcodeproj'
require 'set'

project_path = 'ios/Runner.xcodeproj'
project = Xcodeproj::Project.open(project_path)

# Clean up existing targets if present
existing_app = project.targets.find { |t| t.name == 'Watch' }
existing_app.remove_from_project if existing_app

existing_ext = project.targets.find { |t| t.name == 'WatchExtension' }
existing_ext.remove_from_project if existing_ext

puts "Creating standalone SwiftUI watchOS target..."

# Create a clean standalone application target for watchOS
watch_target = project.new_target(:application, 'Watch', :watchos, '10.0')
watch_target.product_type = 'com.apple.product-type.application'

runner_target = project.targets.find { |t| t.name == 'Runner' }
if runner_target
  runner_target.dependencies.each do |dep|
    dep.remove_from_project if dep.target == watch_target
  end
  runner_target.add_dependency(watch_target)
end

# Configure Watch App Build Settings
watch_target.build_configurations.each do |config|
  settings = config.build_settings
  settings['PRODUCT_NAME'] = 'Watch'
  settings['PRODUCT_BUNDLE_IDENTIFIER'] = 'com.example.mindpalace.66WBCP86PJ.watchkitapp'
  settings['INFOPLIST_FILE'] = 'Watch/Info.plist'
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
  settings['ASSETCATALOG_COMPILER_APPICON_NAME'] = 'AppIcon'
end

# Populate file references for source files
watch_group = project.main_group.find_subpath('Watch', true)
watch_group.set_source_tree('<group>')
watch_group.files.to_a.each do |f|
  f.remove_from_project if f.path && f.path.include?('Watch')
end

Dir.glob('ios/Watch/**/*').each do |file_path|
  next if File.directory?(file_path)
  next if file_path.include?('ExtensionInfo.plist')

  relative_path = file_path.sub(/^ios\//, '')
  file_ref_item = watch_group.new_file(relative_path)

  if file_path.end_with?('.swift')
    watch_target.source_build_phase.add_file_reference(file_ref_item)
  end
end

# Add Watch Assets.xcassets to resources build phase
xcassets_rel_path = 'Watch/Assets.xcassets'
xcassets_abs_path = File.join('ios', xcassets_rel_path)

if File.directory?(xcassets_abs_path)
  xcassets_ref = watch_group.files.find { |f| f.path == xcassets_rel_path } ||
                 watch_group.new_file(xcassets_rel_path)
  unless watch_target.resources_build_phase.files_references.include?(xcassets_ref)
    watch_target.resources_build_phase.add_file_reference(xcassets_ref)
  end
end

watch_target.product_reference.path = 'Watch.app'

# Create shared scheme for building
schemes_dir = Xcodeproj::XCScheme.shared_data_dir(project_path)
FileUtils.mkdir_p(schemes_dir)
scheme_path = File.join(schemes_dir, 'Watch.xcscheme')

unless File.exist?(scheme_path)
  scheme = Xcodeproj::XCScheme.new
  scheme.add_build_target(watch_target)
  scheme.save_as(project_path, 'Watch', true)
end

# Add YoutubeStreamExtractor.swift to the Runner target
runner_target = project.targets.find { |t| t.name == 'Runner' }
if runner_target
  extractor_path = 'Runner/YoutubeStreamExtractor.swift'
  runner_group = project.main_group.find_subpath('Runner', false)
  existing_ref = runner_group.files.find { |f| f.path == extractor_path }
  unless existing_ref
    existing_ref = runner_group.new_file(extractor_path)
  end
  unless runner_target.source_build_phase.files_references.include?(existing_ref)
    runner_target.source_build_phase.add_file_reference(existing_ref)
  end
end   

project.save
puts "Successfully configured standalone Watch target with Runner dependency."