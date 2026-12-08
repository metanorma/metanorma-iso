# frozen_string_literal: true

require_relative "spec_helper"
require "isodoc/iso/docx/round_trip_check"

# rubocop:disable-next RSpec/SpecFilePathFormat
RSpec.describe IsoDoc::Iso::Docx::RoundTripCheck do
  let(:generated_differences) do
    Dir.mktmpdir do |dir|
      path = File.join(dir, "generated.docx")
      build_adapter.convert(source_xml, path)
      described_class.check(path)
    end
  end
  let(:source_xml) do
    minimal_iso_xml(<<~XML)
      <sections>
        <clause id="scope"><fmt-title>Scope</fmt-title><p>Round-trip text.</p></clause>
      </sections>
    XML
  end

  context "with the DIS stage template" do
    let(:differences) do
      described_class.check(IsoDoc::Iso::DocxTemplates.template_path(:dis))
    end

    let(:numbering_levels) { /\Aword\/numbering\.xml \(numbering levels, / }

    it "preserves the package, document and numbering mappings" do
      active_differences = differences.grep_v(numbering_levels)
      expect(active_differences).to be_empty, active_differences.join("\n")
    end

    it "keeps numbering level formats and texts" do
      level_differences = differences.grep(numbering_levels)
      pending "needs uniword fix: lvlText lost on 17 numbering levels; see PR description"
      expect(level_differences).to be_empty, level_differences.join("\n")
    end
  end

  it "preserves a generated DOCX" do
    expect(generated_differences).to be_empty, generated_differences.join("\n")
  end
end
