# frozen_string_literal: true

require "spec_helper"

require "kaleidl"

# The ISO numbering profile the HTML engine (metanorma-document) loads
# from lib/metanorma/iso/label_style.lml.
RSpec.describe Kaleidl do
  let(:path) do
    File.expand_path("../../lib/metanorma/iso/label_style.lml", __dir__)
  end
  let(:source) { File.read(path) }

  it "loads with kaleidl" do
    expect(described_class.load_profile(path)).to be_truthy
  end

  it "names the ISO/IEC style" do
    expect(source).to include('name = "ISO/IEC Label Style"')
  end

  it "names the clause and annex labellers" do
    expect(source).to include('id = "clause_labeller"', 'id = "annex_labeller"')
  end
end
