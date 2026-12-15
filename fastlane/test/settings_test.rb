require "minitest"
require_relative "../actions/lib/settings"

class SettingsTest < Minitest::Test
  MINIMAL = {
    identifier: "com.genflowly.hello",
    name: "Hello",
    team_id: "FQ229A9NBM",
    project: "Hello.xcodeproj",
    scheme: "Hello"
  }.freeze

  def settings(changes = {})
    TemplateLanes::Settings.new(MINIMAL.merge(changes))
  end

  def problems(changes)
    error = assert_raises(ArgumentError) { settings(changes) }
    error.message
  end

  def test_the_required_settings_and_the_defaults
    settings = self.settings
    assert_equal "com.genflowly.hello", settings.identifier
    assert_equal "Hello", settings.name
    assert_equal "FQ229A9NBM", settings.team_id
    assert_equal "Hello.xcodeproj", settings.project
    assert_equal "Hello", settings.scheme
    assert_equal "Hello", settings.app_target
    assert_equal [], settings.test_targets
    assert_equal [], settings.release_values
    assert_equal({ "SENTRY_DSN" => "IOS_SENTRY_DSN" }, settings.secrets)
    assert_equal "BuildSettings", settings.config_dir
    assert_equal "production", settings.release_stage
    assert_equal({}, settings.export_options)
    assert_nil settings.template_dir
    assert_nil settings.components_dir
    assert settings.frozen?
  end

  def test_every_optional_setting
    settings = self.settings(
      app_target: "HelloApp",
      test_targets: %w[HelloTests HelloUITests],
      release_values: %w[SENTRY_DSN API_BASE_URL],
      secrets: { "API_KEY" => "IOS_API_KEY" },
      config_dir: "Config",
      release_stage: "staging",
      export_options: { iCloudContainerEnvironment: "Production" },
      template_dir: "..",
      components_dir: "../.components"
    )
    assert_equal "HelloApp", settings.app_target
    assert_equal %w[HelloTests HelloUITests], settings.test_targets
    assert_equal %w[SENTRY_DSN API_BASE_URL], settings.release_values
    assert_equal({ "SENTRY_DSN" => "IOS_SENTRY_DSN", "API_KEY" => "IOS_API_KEY" }, settings.secrets)
    assert_equal "Config", settings.config_dir
    assert_equal "staging", settings.release_stage
    assert_equal({ iCloudContainerEnvironment: "Production" }, settings.export_options)
    assert_equal "..", settings.template_dir
    assert_equal "../.components", settings.components_dir
  end

  def test_the_app_can_point_sentry_dsn_at_another_variable
    assert_equal({ "SENTRY_DSN" => "HELLO_DSN" }, settings(secrets: { "SENTRY_DSN" => "HELLO_DSN" }).secrets)
  end

  def test_not_a_hash
    error = assert_raises(ArgumentError) { TemplateLanes::Settings.new(nil) }
    assert_match(/must be a Hash/, error.message)
  end

  def test_every_missing_setting_is_named_at_once
    message = problems(identifier: nil, scheme: " ")
    assert_match(/identifier is missing/, message)
    assert_match(/scheme is missing/, message)
  end

  def test_an_unknown_setting_is_named
    assert_match(/:schemes is not a setting \(known: identifier/, problems(schemes: "Hello"))
  end

  def test_wrong_types
    message = problems(test_targets: "HelloTests", secrets: [], name: 3)
    assert_match(/test_targets must be a Array/, message)
    assert_match(/secrets must be a Hash/, message)
    assert_match(/name must be a String/, message)
  end

  def test_the_team_id_and_project_are_checked
    assert_match(/team_id must be the 10-character Apple team ID/, problems(team_id: "team"))
    assert_match(/project must be the path of a .xcodeproj/, problems(project: "Hello.xcworkspace"))
  end

  def test_lists_hold_names
    assert_match(/test_targets must list names/, problems(test_targets: ["HelloTests", ""]))
    assert_match(/release_values must list names/, problems(release_values: [:SENTRY_DSN]))
  end

  def test_secrets_map_names_to_names
    assert_match(/secrets must map build setting names/, problems(secrets: { "API URL" => "IOS_API_URL" }))
    assert_match(/secrets must map build setting names/, problems(secrets: { "API_URL" => "" }))
  end
end
