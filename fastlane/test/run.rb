# Runs the lane helper tests and fails when they cover less than 85% of the helpers' lines.
#
#   ruby fastlane/test/run.rb
#
# Coverage comes from Ruby's own Coverage module and the tests use minitest, which ships with Ruby, so nothing needs
# installing. The helpers are loaded after Coverage starts, so every line they run is counted.
require "coverage"

THRESHOLD = 85.0
LIB = File.expand_path("../actions/lib", __dir__)

Coverage.start(lines: true)
Dir[File.join(LIB, "*.rb")].sort.each { |file| require file }
require "minitest"
Dir[File.join(__dir__, "*_test.rb")].sort.each { |file| require file }

passed = Minitest.run(ARGV)

files = Coverage.result.select { |file, _| file.start_with?("#{LIB}/") }.map do |file, result|
  lines = result[:lines].compact
  [File.basename(file), lines.count(&:positive?), lines.size]
end
covered = files.map { |_, hit, _| hit }.sum
total = files.map { |_, _, size| size }.sum
percent = total.zero? ? 100.0 : covered * 100.0 / total

puts
puts "Lane helper coverage"
files.sort.each { |name, hit, size| puts format("  %-20s %6.2f%%  %d/%d lines", name, size.zero? ? 100.0 : hit * 100.0 / size, hit, size) }
puts format("  %-20s %6.2f%%  %d/%d lines", "total", percent, covered, total)
if percent < THRESHOLD
  warn format("Lane helper coverage is %.2f%%, under %.0f%%.", percent, THRESHOLD)
  exit 1
end
exit(passed ? 0 : 1)
