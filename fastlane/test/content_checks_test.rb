require "fileutils"
require "minitest"
require "tmpdir"
require_relative "../actions/lib/content_checks"

class ContentChecksTest < Minitest::Test
  K = TemplateLanes::ContentChecks

  def setup
    @root = Dir.mktmpdir
    @packages = File.join(@root, "build", "SourcePackages")
  end

  def teardown
    FileUtils.rm_rf(@root)
  end

  def make(path)
    FileUtils.mkdir_p(File.dirname(path))
    FileUtils.touch(path)
  end

  def locate(name, explicit: nil, marker: "scripts/localization.py")
    K.locate(name, setting: :template_dir, explicit: explicit, root: @root, packages_dir: @packages, marker: marker)
  end

  def test_finds_swiftpms_clone
    make(File.join(@packages, "checkouts", "ios-app-template", "scripts", "localization.py"))
    assert_equal File.join(@packages, "checkouts", "ios-app-template"), locate(K::TEMPLATE)
  end

  def test_an_explicit_folder_wins
    make(File.join(@packages, "checkouts", "ios-app-template", "scripts", "localization.py"))
    make(File.join(@root, "vendor", "template", "scripts", "localization.py"))
    assert_equal File.join(@root, "vendor", "template"), locate(K::TEMPLATE, explicit: "vendor/template")
  end

  def test_a_missing_clone_says_how_to_fix_it
    error = assert_raises(ArgumentError) { locate(K::COMPONENTS, marker: "agents") }
    assert_match(/No ios-components checkout with agents in .*SourcePackages\/checkouts/, error.message)
    assert_match(/set template_dir in APP_SETTINGS/, error.message)
  end

  def test_a_wrong_explicit_folder_is_named
    error = assert_raises(ArgumentError) { locate(K::TEMPLATE, explicit: "nowhere") }
    assert_match(/template_dir is "nowhere", and .*nowhere has no scripts\/localization.py/, error.message)
  end

  def test_the_commands
    coverage, translations, agents = K.commands("/t", "/c", result_bundle: "/app/build/tests/tests.xcresult")
    assert_equal ["python3", "/t/scripts/coverage_gate.py", "/app/build/tests/tests.xcresult", "--config", "coverage.json"], coverage
    assert_equal ["python3", "/t/scripts/localization.py", "check"], translations
    assert_equal ["python3", "/t/scripts/agents_check.py", "check", "--blocks", "/t/agents", "--blocks", "/c/agents", "AGENTS.md"], agents
  end
end
