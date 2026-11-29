require 'xcodeproj'

project_path = 'ios/Runner.xcodeproj'

puts "OPENING PROJECT"

project = Xcodeproj::Project.open(project_path)

puts "PROJECT OPENED"

puts "EXISTING TARGETS:"
project.targets.each do |t|
  puts "- #{t.name}"
end

begin

  puts "CREATING TARGET"

  watch_target = project.new_target(
    :application_watchapp2,
    'WaypointWatch',
    :watchos,
    '10.0'
  )

  puts "TARGET CREATED"

  project.save

  puts "PROJECT SAVED"

rescue => e

  puts "ERROR:"
  puts e.message
  puts e.backtrace

end