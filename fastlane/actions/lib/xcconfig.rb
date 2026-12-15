module TemplateLanes
  # The CI xcconfig: the stage's file and the secrets. Passed to xcodebuild with -xcconfig it outranks the target's
  # own xcconfig, so what it says is what ships.
  module Xcconfig
    SETTING_NAME = /\A[A-Za-z_][A-Za-z0-9_]*\z/.freeze
    STAGE = /\A[A-Za-z0-9_-]+\z/.freeze

    module_function

    # `//` starts a comment in an xcconfig value, so a URL's `//` is written as `/$()/`, which expands back to `//`.
    def escape(value)
      value.gsub("//", "/$()/")
    end

    # values maps build setting names to their values; an empty value is left out, so the stage's own value stands.
    def render(stage, values = {}, environments_dir: "Environments")
      raise ArgumentError, "#{stage.inspect} is not a stage name" unless stage.to_s =~ STAGE

      lines = ["#include \"#{environments_dir}/#{stage}.xcconfig\""]
      values.each do |name, value|
        raise ArgumentError, "#{name.inspect} is not a build setting name" unless name.to_s =~ SETTING_NAME

        text = value.to_s.strip
        next if text.empty?
        raise ArgumentError, "#{name} has a line break, which an xcconfig value can't hold" if text =~ /[\r\n]/

        lines << "#{name} = #{escape(text)}"
      end
      lines.join("\n") + "\n"
    end
  end
end
