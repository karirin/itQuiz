require 'xcodeproj'
require 'fileutils'

root = File.expand_path('..', __dir__)
output = File.expand_path(ARGV.fetch(0))
FileUtils.mkdir_p(output)
project = Xcodeproj::Project.new(File.join(output, 'VideoPracticeQA.xcodeproj'))
tests = project.new_target(:ui_test_bundle, 'VideoPracticeUITests', :ios, '16.0')
tests.source_build_phase.add_file_reference(project.main_group.new_file(File.join(root, 'Tests/LearningVideoPracticePreviewUITests.swift')))
tests.source_build_phase.add_file_reference(project.main_group.new_file(File.join(root, 'Tests/LearningVideoAddedPracticeUITests.swift')))
tests.resources_build_phase.add_file_reference(project.main_group.new_file(File.join(root, 'Quiz/LearningVideoPracticeBank.json')))
tests.build_configurations.each do |configuration|
  configuration.build_settings.merge!({
    'SWIFT_VERSION' => '5.0', 'GENERATE_INFOPLIST_FILE' => 'YES',
    'CODE_SIGN_STYLE' => 'Automatic', 'DEVELOPMENT_TEAM' => 'F3XS565TSX',
    'PRODUCT_BUNDLE_IDENTIFIER' => 'Swift-Beginners-app.it.video.practiceqa',
    'IPHONEOS_DEPLOYMENT_TARGET' => '16.0', 'TARGETED_DEVICE_FAMILY' => '1,2'
  })
end
project.save
scheme = Xcodeproj::XCScheme.new
scheme.add_build_target(tests)
scheme.add_test_target(tests)
scheme.save_as(project.path, 'VideoPracticeQA')
puts project.path
