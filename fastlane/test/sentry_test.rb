require "minitest"
require_relative "../actions/lib/sentry"

class SentryTest < Minitest::Test
  S = TemplateLanes::Sentry

  def test_the_release_name
    assert_equal "com.genflowly.hello@1.4.2+57", S.release_name("com.genflowly.hello", "1.4.2", 57)
  end

  def test_the_release_is_made_then_its_commits_and_symbols_added
    commands = S.commands("com.genflowly.hello@1.4.2+57", "/tmp/dsyms")
    assert_equal ["sentry-cli", "releases", "new", "com.genflowly.hello@1.4.2+57"], commands[0]
    assert_equal ["sentry-cli", "releases", "set-commits", "com.genflowly.hello@1.4.2+57", "--auto", "--ignore-missing"], commands[1]
    assert_equal ["sentry-cli", "debug-files", "upload", "--include-sources", "/tmp/dsyms"], commands[2]
    assert_equal ["sentry-cli", "releases", "finalize", "com.genflowly.hello@1.4.2+57"], commands[3]
    refute(commands.flatten.any? { |part| part.include?("token") })
  end
end
