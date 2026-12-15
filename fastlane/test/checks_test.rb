require "minitest"
require_relative "../actions/lib/checks"

class ChecksTest < Minitest::Test
  C = TemplateLanes::Checks

  def test_set_values_pass
    settings = { "SENTRY_DSN" => "https://key@o1.ingest.sentry.io/42", "API_BASE_URL" => "https://api.example.com" }
    assert_equal [], C.release_value_problems(settings, %w[SENTRY_DSN API_BASE_URL])
  end

  def test_an_empty_or_missing_value_is_named
    assert_equal ["API_BASE_URL is empty", "SENTRY_DSN is empty"], C.release_value_problems({ "API_BASE_URL" => " " }, %w[API_BASE_URL SENTRY_DSN])
  end

  def test_a_placeholder_is_named
    problems = C.release_value_problems({ "CLIENT_ID" => "REPLACE_WITH_AUTH0_CLIENT_ID", "HOST" => "https://REPLACE_WITH_HOST/api" }, %w[CLIENT_ID HOST])
    assert_equal ["CLIENT_ID is still the placeholder REPLACE_WITH_AUTH0_CLIENT_ID", "HOST is still the placeholder REPLACE_WITH_HOST"], problems
  end

  def test_an_unexpanded_reference_is_named
    problems = C.release_value_problems({ "API" => "$(API_HOST)/v1", "KEY" => "${KEY}", "OPEN" => "x$(" }, %w[API KEY OPEN])
    assert_equal ["API has $(API_HOST), which nothing expanded", "KEY has ${KEY}, which nothing expanded", "OPEN has $(, which nothing expanded"], problems
  end

  def test_the_placeholder_rule_is_configkits
    values = { "A" => "x REPLACE_WITH_ y", "B" => "a$(b", "C" => "a${b", "D" => "\t", "E" => "fine" }
    assert_equal %w[A B C D], C.release_value_problems(values, %w[A B C D E]).map { |problem| problem.split.first }
  end

  def test_a_url_cut_short_by_a_double_slash_is_named
    problems = C.release_value_problems({ "API_BASE_URL" => "https:", "OK" => "https://api.example.com", "PORT" => "8080" }, %w[API_BASE_URL OK PORT])
    assert_equal ["API_BASE_URL is \"https:\", a URL cut short by an unescaped // (write it as /$()/ in the xcconfig)"], problems
  end

  def test_only_the_required_values_are_checked
    assert_equal [], C.release_value_problems({ "OTHER" => "" }, [])
  end

  def test_missing_secrets_are_listed_in_order
    env = { "APP_STORE_CONNECT_API_KEY_ID" => "K", "APP_STORE_CONNECT_API_ISSUER_ID" => " ", "IOS_DISTRIBUTION_CERT_P12" => "cert" }
    assert_equal %w[APP_STORE_CONNECT_API_ISSUER_ID APP_STORE_CONNECT_API_KEY_P8], C.missing(env, C::CONNECT_SECRETS)
    assert_equal [], C.missing(env, C::SIGNING_SECRETS)
  end

  def test_without_a_dsn_sentry_needs_nothing
    assert_equal [], C.missing_for_sentry("", {})
    assert_equal [], C.missing_for_sentry(nil, {})
  end

  def test_with_a_dsn_the_sentry_upload_needs_its_credentials
    env = { "SENTRY_ORG" => "genflowly", "SENTRY_PROJECT" => "hello" }
    assert_equal ["SENTRY_AUTH_TOKEN"], C.missing_for_sentry("https://key@o1.ingest.sentry.io/42", env)
    assert_equal [], C.missing_for_sentry("https://key@o1.ingest.sentry.io/42", env.merge("SENTRY_AUTH_TOKEN" => "t"))
  end
end
