# frozen_string_literal: true

require "spec_helper"

require "kaleidl"

# The ISO numbering profile the HTML engine (metanorma-document) loads
# from lib/metanorma/iso/label_style.lml.
RSpec.describe "the ISO LADL label-style profile" do
  let(:path) do
    File.expand_path("../../lib/metanorma/iso/label_style.lml", __dir__)
  end

  it "loads with kaleidl" do
    expect(Kaleidl.load_profile(path)).to be_truthy
  end

  it "names the ISO/IEC style and its clause and annex labellers" do
    source = File.read(path)
    expect(source).to include('name = "ISO/IEC Label Style"')
    expect(source).to include('id = "clause_labeller"', 'id = "annex_labeller"')
  end
end
