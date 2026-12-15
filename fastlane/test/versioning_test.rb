require "minitest"
require_relative "../actions/lib/versioning"

class VersioningTest < Minitest::Test
  V = TemplateLanes::Versioning

  def test_with_none_seen_the_floor_is_the_version
    assert_equal "1.0", V.next_version("1.0")
    assert_equal "1.0.0", V.next_version("1.0.0", nil, nil)
  end

  def test_one_patch_above_testflight
    assert_equal "1.4.3", V.next_version("1.0", "1.4.2", nil)
  end

  def test_one_patch_above_the_live_version
    assert_equal "1.4.3", V.next_version("1.0", nil, "1.4.2")
  end

  def test_the_highest_of_testflight_and_live
    assert_equal "1.5.1", V.next_version("1.0", "1.5.0", "1.4.9")
    assert_equal "2.0.1", V.next_version("1.0", "1.9.9", "2.0.0")
  end

  def test_a_raised_floor_starts_a_new_minor
    assert_equal "1.5.0", V.next_version("1.5.0", "1.4.7", "1.4.2")
    assert_equal "2.0", V.next_version("2.0", "1.9.3")
  end

  def test_a_floor_already_reached_is_passed
    assert_equal "1.5.1", V.next_version("1.5.0", "1.5.0")
    assert_equal "1.5.1", V.next_version("1.5", "1.5")
  end

  def test_short_versions_are_bumped_as_three_numbers
    assert_equal "1.4.1", V.next_version("1.0", "1.4")
    assert_equal "2.0.1", V.next_version("1", "2")
  end

  def test_a_version_app_store_connect_wouldnt_take_is_named
    error = assert_raises(ArgumentError) { V.next_version("1.0b", "1.0") }
    assert_match(/MARKETING_VERSION "1.0b" is not an App Store version/, error.message)
    error = assert_raises(ArgumentError) { V.next_version("1.0", "1.2.3.4") }
    assert_match(/App Store Connect's version "1.2.3.4"/, error.message)
  end

  def test_the_build_number_is_the_latest_plus_one
    assert_equal 1, V.next_build(nil)
    assert_equal 1, V.next_build(0)
    assert_equal 58, V.next_build(57)
    assert_equal 58, V.next_build(" 57 ")
  end

  def test_a_build_number_that_isnt_whole_is_named
    error = assert_raises(ArgumentError) { V.next_build("1.0.57") }
    assert_match(/"1.0.57" is not a whole number/, error.message)
  end

  def test_the_tag
    assert_equal "app-v1.4.2+57", V.tag("1.4.2", 57)
  end
end
