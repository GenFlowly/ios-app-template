require "json"

module TemplateLanes
  # Build settings as xcodebuild resolves them, after every xcconfig and the command line.
  module BuildSettings
    module_function

    # output is `xcodebuild -showBuildSettings -json`; anything xcodebuild prints before the JSON is skipped.
    def for_target(output, target)
      start = output.index(/^\[/)
      raise ArgumentError, "xcodebuild printed no build settings" if start.nil?

      entries = JSON.parse(output[start..-1])
      entry = entries.find { |candidate| candidate["target"] == target }
      raise ArgumentError, "xcodebuild has no build settings for the target #{target}" if entry.nil?

      entry["buildSettings"]
    end
  end
end
