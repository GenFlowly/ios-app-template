require "minitest"
require_relative "../actions/lib/xcconfig"

class XcconfigTest < Minitest::Test
  X = TemplateLanes::Xcconfig

  def test_the_stage_alone
    assert_equal "#include \"Environments/production.xcconfig\"\n", X.render("production")
  end

  def test_secrets_follow_the_stage
    text = X.render("development", { "API_KEY" => "abc", "FEATURE" => " on " })
    assert_equal "#include \"Environments/development.xcconfig\"\nAPI_KEY = abc\nFEATURE = on\n", text
  end

  def test_every_double_slash_is_escaped
    text = X.render("production", { "SENTRY_DSN" => "https://key@o1.ingest.sentry.io/42", "MIRROR" => "https://a.example//b" })
    assert_includes text, "SENTRY_DSN = https:/$()/key@o1.ingest.sentry.io/42\n"
    assert_includes text, "MIRROR = https:/$()/a.example/$()/b\n"
    assert_equal "no slashes", X.escape("no slashes")
  end

  def test_empty_values_leave_the_stage_value_alone
    assert_equal "#include \"Environments/local.xcconfig\"\n", X.render("local", { "SENTRY_DSN" => nil, "API_KEY" => "  " })
  end

  def test_another_environments_folder
    assert_equal "#include \"Stages/local.xcconfig\"\n", X.render("local", {}, environments_dir: "Stages")
  end

  def test_a_bad_stage
    assert_raises(ArgumentError) { X.render("../secrets") }
    assert_raises(ArgumentError) { X.render("") }
  end

  def test_a_bad_setting_name
    error = assert_raises(ArgumentError) { X.render("local", { "API KEY" => "x" }) }
    assert_match(/"API KEY" is not a build setting name/, error.message)
  end

  def test_a_value_with_a_line_break
    error = assert_raises(ArgumentError) { X.render("local", { "API_KEY" => "a\nOTHER = b" }) }
    assert_match(/API_KEY has a line break/, error.message)
  end
end
