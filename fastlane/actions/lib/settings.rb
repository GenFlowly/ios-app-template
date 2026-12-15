module TemplateLanes
  # The app's own settings for the shared lanes: the hash its Fastfile sets as APP_SETTINGS before the import.
  # Every problem is reported at once, when the Fastfile is read, so a typo never reaches a lane.
  class Settings
    TYPES = {
      identifier: String,
      name: String,
      team_id: String,
      project: String,
      scheme: String,
      app_target: String,
      test_targets: Array,
      release_values: Array,
      secrets: Hash,
      config_dir: String,
      release_stage: String,
      export_options: Hash,
      template_dir: String,
      components_dir: String
    }.freeze
    REQUIRED = %i[identifier name team_id project scheme].freeze
    SETTING_NAME = /\A[A-Za-z_][A-Za-z0-9_]*\z/.freeze
    DEFAULT_SECRETS = { "SENTRY_DSN" => "IOS_SENTRY_DSN" }.freeze

    attr_reader(*TYPES.keys)

    def initialize(values)
      raise ArgumentError, "APP_SETTINGS must be a Hash, such as { identifier: \"com.genflowly.hello\", ... }" unless values.is_a?(Hash)

      problems = Settings.problems(values)
      raise ArgumentError, "APP_SETTINGS: #{problems.join('; ')}" unless problems.empty?

      @identifier = values[:identifier]
      @name = values[:name]
      @team_id = values[:team_id]
      @project = values[:project]
      @scheme = values[:scheme]
      @app_target = values[:app_target] || values[:scheme]
      @test_targets = values.fetch(:test_targets, []).dup.freeze
      @release_values = values.fetch(:release_values, []).dup.freeze
      @secrets = DEFAULT_SECRETS.merge(values.fetch(:secrets, {})).freeze
      @config_dir = values.fetch(:config_dir, "BuildSettings")
      @release_stage = values.fetch(:release_stage, "production")
      @export_options = values.fetch(:export_options, {}).dup.freeze
      @template_dir = values[:template_dir]
      @components_dir = values[:components_dir]
      freeze
    end

    def self.problems(values)
      problems = (values.keys - TYPES.keys).map { |key| "#{key.inspect} is not a setting (known: #{TYPES.keys.join(', ')})" }
      REQUIRED.each { |key| problems << "#{key} is missing" if values[key].to_s.strip.empty? }
      TYPES.each do |key, type|
        problems << "#{key} must be a #{type}" unless values[key].nil? || values[key].is_a?(type)
      end
      return problems unless problems.empty?

      problems << "team_id must be the 10-character Apple team ID" unless values[:team_id] =~ /\A[A-Z0-9]{10}\z/
      problems << "project must be the path of a .xcodeproj" unless values[:project].end_with?(".xcodeproj")
      %i[test_targets release_values].each do |key|
        problems << "#{key} must list names" unless Array(values[key]).all? { |name| name.is_a?(String) && !name.empty? }
      end
      unless (values[:secrets] || {}).all? { |setting, variable| setting.to_s =~ SETTING_NAME && variable.to_s =~ SETTING_NAME }
        problems << "secrets must map build setting names to environment variable names"
      end
      problems
    end
  end
end
