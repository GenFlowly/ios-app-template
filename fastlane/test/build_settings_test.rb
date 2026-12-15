require "minitest"
require_relative "../actions/lib/build_settings"

class BuildSettingsTest < Minitest::Test
  B = TemplateLanes::BuildSettings
  OUTPUT = <<~TEXT.freeze
    Resolve Package Graph
    [
      {"action": "build", "target": "HelloTests", "buildSettings": {"SENTRY_DSN": ""}},
      {"action": "build", "target": "Hello", "buildSettings": {"SENTRY_DSN": "https://key@o1.ingest.sentry.io/42", "MARKETING_VERSION": "1.4"}}
    ]
  TEXT

  def test_the_targets_settings
    settings = B.for_target(OUTPUT, "Hello")
    assert_equal "https://key@o1.ingest.sentry.io/42", settings["SENTRY_DSN"]
    assert_equal "1.4", settings["MARKETING_VERSION"]
  end

  def test_json_alone
    assert_equal({ "A" => "1" }, B.for_target('[{"target": "Hello", "buildSettings": {"A": "1"}}]', "Hello"))
  end

  def test_a_target_xcodebuild_didnt_list
    error = assert_raises(ArgumentError) { B.for_target(OUTPUT, "Other") }
    assert_match(/no build settings for the target Other/, error.message)
  end

  def test_no_json_at_all
    error = assert_raises(ArgumentError) { B.for_target("xcodebuild: error: nope\n", "Hello") }
    assert_match(/printed no build settings/, error.message)
  end
end
