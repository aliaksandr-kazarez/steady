# Adds the live glucose view (Live Activity) sources to
# app/ios/Runner.xcodeproj: the shared state and attributes to both the app
# and the SteadyWidgets extension, the views and the widget to the
# extension, and the app's controller to Runner. Safe to run again.
#   gem install xcodeproj && ruby tools/ios/add_live_activity.rb
require "xcodeproj"

root = File.expand_path("../../app/ios", __dir__)
project = Xcodeproj::Project.open(File.join(root, "Runner.xcodeproj"))
runner = project.targets.find { |t| t.name == "Runner" }
widget = project.targets.find { |t| t.name == "SteadyWidgets" }
abort "SteadyWidgets target missing" unless widget

widgets_group = project.main_group.children.find { |g| g.respond_to?(:path) && g.path == "SteadyWidgets" }
runner_group = project.main_group.children.find { |g| g.respond_to?(:path) && g.path == "Runner" }

def file_in(group, name)
  group.files.find { |f| f.path == name } || group.new_file(name)
end

def add(target, ref)
  return if target.source_build_phase.files_references.include?(ref)
  target.source_build_phase.add_file_reference(ref)
end

shared = %w[LiveGlanceState.swift LiveGlanceAttributes.swift].map { |n| file_in(widgets_group, n) }
extension_only = %w[LiveGlanceViews.swift LiveGlanceWidget.swift].map { |n| file_in(widgets_group, n) }
model = file_in(widgets_group, "GlanceModel.swift")
controller = file_in(runner_group, "LiveGlanceActivity.swift")

(shared + extension_only).each { |ref| add(widget, ref) }
(shared + [model, controller]).each { |ref| add(runner, ref) }

project.save
puts "Live Activity sources are in place"
