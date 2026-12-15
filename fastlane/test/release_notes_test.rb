require "minitest"
require_relative "../actions/lib/release_notes"

class ReleaseNotesTest < Minitest::Test
  N = TemplateLanes::ReleaseNotes

  def test_the_subjects_since_the_previous_tag
    text = N.what_to_test(["fix: the list scrolls again (UA-12)", "feat: settings (UA-9)"], "app-v1.4.1+56")
    assert_equal "Changes since app-v1.4.1+56:\n- fix: the list scrolls again (UA-12)\n- feat: settings (UA-9)", text
  end

  def test_with_no_previous_tag
    assert_equal "Changes:\n- feat: first screen", N.what_to_test(["feat: first screen"], nil)
  end

  def test_no_commits_since_the_previous_tag
    assert_equal "No code changes since app-v1.4.1+56.", N.what_to_test([], "app-v1.4.1+56")
    assert_equal "The first tagged build.", N.what_to_test(["", "  "], nil)
  end

  def test_blank_subjects_are_dropped_and_others_trimmed
    assert_equal "Changes:\n- a\n- b", N.what_to_test(["  a ", "", "b"], nil)
  end

  def test_a_long_list_stays_within_the_limit_and_says_how_many_are_left
    subjects = (1..300).map { |n| "feat: change number #{n} with a subject long enough to add up" }
    text = N.what_to_test(subjects, "app-v1.0.0+1")
    assert_operator text.length, :<=, N::LIMIT
    assert text.start_with?("Changes since app-v1.0.0+1:\n- feat: change number 1 ")
    shown = text.lines.count { |line| line.start_with?("- feat:") }
    assert_match(/\n- …and #{300 - shown} more\z/, text)
  end

  def test_a_list_that_just_fits_has_no_remainder
    subjects = ["x" * (N::LIMIT - "Changes:\n- ".length)]
    assert_equal "Changes:\n- #{subjects.first}", N.what_to_test(subjects, nil)
  end

  def test_one_subject_longer_than_the_limit
    assert_equal "Changes:\n- …and 1 more", N.what_to_test(["y" * (N::LIMIT + 1)], nil)
  end
end
