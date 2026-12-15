module TemplateLanes
  # TestFlight's "What to test": the commit subjects since the previous upload's tag.
  module ReleaseNotes
    LIMIT = 4000

    module_function

    # subjects come newest first, as `git log` lists them. The text stays within App Store Connect's 4000 characters,
    # ending with how many subjects didn't fit.
    def what_to_test(subjects, previous_tag)
      items = subjects.map(&:strip).reject(&:empty?).map { |subject| "- #{subject}" }
      return previous_tag ? "No code changes since #{previous_tag}." : "The first tagged build." if items.empty?

      header = previous_tag ? "Changes since #{previous_tag}:" : "Changes:"
      text = lambda do |kept|
        rest = items.size - kept
        ([header] + items.first(kept) + (rest.zero? ? [] : ["- …and #{rest} more"])).join("\n")
      end
      kept = items.size
      kept -= 1 while kept.positive? && text.call(kept).length > LIMIT
      text.call(kept)
    end
  end
end
