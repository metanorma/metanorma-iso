# frozen_string_literal: true

require_relative "spec_helper"

RSpec.describe "image processing boundary" do
  root = File.expand_path("../../../..", __dir__)

  it "does not reference Vectory or load image gems directly" do
    offenders = Dir.glob(File.join(root, "lib", "**", "*.rb")).select do |path|
      source = File.read(path)
      source.match?(/vectory/i) ||
        source.match?(
          /^\s*require\s+["'](?:claricle|eikogram\/svg|image_size)["']/,
        )
    end
    expect(offenders).to be_empty
  end
end
