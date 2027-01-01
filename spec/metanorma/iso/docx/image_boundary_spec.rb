# frozen_string_literal: true

require_relative "spec_helper"

RSpec.describe "image processing boundary" do
  root = File.expand_path("../../../..", __dir__)
  retired = %w[Vec tory].join
  direct = [%w[clar icle].join, %w[eiko gram/svg].join, %w[image _size].join,
            %w[Image Size].join]
  forbidden = Regexp.new(
    [retired, *direct].map { |name| "\\b#{Regexp.escape(name)}\\b" }.join("|"),
    Regexp::IGNORECASE,
  )

  it "does not reference the retired vector gem or load image libraries directly" do
    files = Dir.glob(File.join(root, "{lib,spec}", "**", "*.rb")) +
      Dir.glob(File.join(root, "*.gemspec"))
    offenders = files.select do |path|
      File.expand_path(path) != __FILE__ &&
        File.read(path).match?(forbidden)
    end
    expect(offenders).to be_empty
  end

  it "does not define the retired vector constant" do
    expect(Object.const_defined?(retired, false)).to be false
  end
end
