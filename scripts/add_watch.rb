require 'xcodeproj'

project_path = 'ios/Runner.xcodeproj'
project = Xcodeproj::Project.open(project_path)

# Check if target already exists to prevent duplicates
unless project.targets.any? { |t| t.name == 'WaypointWatch' }
  puts "Adding WaypointWatch target programmatically..."
  
  # Create the watchOS application target
  watch_target = project.new_target(:application_watchapp2, 'WaypointWatch', :watchos, '10.0')
  
  # Add the watch files group and reference sources
  watch_group = project.main_group.find_subpath('WaypointWatch', true)
  watch_group.set_source_tree('<group>')
  
  Dir.glob('ios/WaypointWatch/*.swift').each do |file_path|
    file_ref = watch_group.new_file(file_path)
    watch_target.source_build_phase.add_file_reference(file_ref)
  end

  project.save
  puts "Successfully updated project.pbxproj for watchOS!"
else
  puts "WaypointWatch target already exists."
end