# Adds the SteadyWidgets WidgetKit extension to app/ios/Runner.xcodeproj
# and embeds it in Runner. Run once (it refuses to add the target twice):
#   gem install xcodeproj && ruby tools/ios/add_widget_target.rb
# Kept for the record and for rebuilding the target if the project is
# regenerated.
require "xcodeproj"

root = File.expand_path("../../app/ios", __dir__)
project = Xcodeproj::Project.open(File.join(root, "Runner.xcodeproj"))
abort "SteadyWidgets already exists" if project.targets.any? { |t| t.name == "SteadyWidgets" }

runner = project.targets.find { |t| t.name == "Runner" }
widget = project.new_target(:app_extension, "SteadyWidgets", :ios, "16.0", nil, :swift)

group = project.main_group.new_group("SteadyWidgets", "SteadyWidgets")
%w[SteadyWidgets.swift GlanceModel.swift GlanceViews.swift].each do |name|
  widget.source_build_phase.add_file_reference(group.new_file(name))
end
group.new_file("Info.plist")
group.new_file("SteadyWidgets.entitlements")
%w[WidgetKit SwiftUI].each do |fw|
  ref = project.frameworks_group.new_file("System/Library/Frameworks/#{fw}.framework", :sdk_root)
  widget.frameworks_build_phase.add_file_reference(ref)
end

# Same Flutter xcconfigs as Runner, so FLUTTER_BUILD_NAME and
# FLUTTER_BUILD_NUMBER (the version and build in Info.plist) match the app.
widget.build_configurations.each do |config|
  base = runner.build_configurations.find { |c| c.name == config.name }
  config.base_configuration_reference = base.base_configuration_reference
  s = config.build_settings
  s["PRODUCT_BUNDLE_IDENTIFIER"] = "io.github.aliaksandrkazarez.steady.widgets"
  s["PRODUCT_NAME"] = "$(TARGET_NAME)"
  s["INFOPLIST_FILE"] = "SteadyWidgets/Info.plist"
  s["GENERATE_INFOPLIST_FILE"] = "NO"
  s["CODE_SIGN_ENTITLEMENTS"] = "SteadyWidgets/SteadyWidgets.entitlements"
  s["CODE_SIGN_STYLE"] = "Automatic"
  s["IPHONEOS_DEPLOYMENT_TARGET"] = "16.0"
  s["SWIFT_VERSION"] = "5.0"
  s["TARGETED_DEVICE_FAMILY"] = "1"
  s["SKIP_INSTALL"] = "YES"
  s["APPLICATION_EXTENSION_API_ONLY"] = "YES"
  s["LD_RUNPATH_SEARCH_PATHS"] = ["$(inherited)", "@executable_path/Frameworks", "@executable_path/../../Frameworks"]
  s["SWIFT_EMIT_LOC_STRINGS"] = "YES"
  s["ENABLE_BITCODE"] = "NO"
end

runner.add_dependency(widget)
embed = project.new(Xcodeproj::Project::Object::PBXCopyFilesBuildPhase)
embed.name = "Embed Foundation Extensions"
embed.symbol_dst_subfolder_spec = :plug_ins
embed.dst_path = ""
build_file = embed.add_file_reference(widget.product_reference)
build_file.settings = { "ATTRIBUTES" => ["RemoveHeadersOnCopy"] }
# Before Flutter's "Thin Binary" script, or Xcode reports a build cycle.
thin = runner.build_phases.index { |p| p.respond_to?(:name) && p.name == "Thin Binary" }
runner.build_phases.insert(thin || runner.build_phases.length, embed)

project.root_object.attributes["TargetAttributes"][widget.uuid] = { "CreatedOnToolsVersion" => "16.0" }
project.save
puts "Added SteadyWidgets (#{widget.uuid})"
