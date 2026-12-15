module TemplateLanes
  # The version, build number and tag of an upload, from what App Store Connect has seen.
  module Versioning
    TAG_PREFIX = "app-v".freeze
    VERSION = /\A\d+(\.\d+){0,2}\z/.freeze

    module_function

    # One patch above the highest version App Store Connect has seen, counting TestFlight and the live version.
    # The Xcode target's MARKETING_VERSION is the floor, so raising it there starts a new minor or major.
    def next_version(floor, *seen)
      floor_version = parse(floor, "MARKETING_VERSION")
      highest = seen.compact.map { |version| parse(version, "App Store Connect's version") }.max
      return floor.to_s if highest.nil?

      major, minor, patch = (highest.segments + [0, 0, 0]).first(3)
      bumped = Gem::Version.new("#{major}.#{minor}.#{patch + 1}")
      floor_version > bumped ? floor.to_s : bumped.to_s
    end

    # The latest TestFlight build number + 1, so build numbers only go up, across every version.
    def next_build(latest)
      text = latest.to_s.strip
      return 1 if text.empty?
      raise ArgumentError, "TestFlight's latest build number #{text.inspect} is not a whole number" unless text =~ /\A\d+\z/

      text.to_i + 1
    end

    # The git tag on an uploaded commit, such as app-v1.4.2+57.
    def tag(version, build)
      "#{TAG_PREFIX}#{version}+#{build}"
    end

    def parse(version, what)
      text = version.to_s.strip
      raise ArgumentError, "#{what} #{text.inspect} is not an App Store version (one to three numbers, such as 1.4.2)" unless text =~ VERSION

      Gem::Version.new(text)
    end
  end
end
