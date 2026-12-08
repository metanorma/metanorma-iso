# frozen_string_literal: true

require_relative "spec_helper"
require "isodoc/iso/docx/round_trip_check"

RSpec.describe IsoDoc::Iso::Docx::RoundTripCheck do
  it "preserves the DIS stage template" do
    differences = described_class.check(IsoDoc::Iso::DocxTemplates.template_path(:dis))
    expect(differences).to be_empty, differences.join("\n")
  end

  it "preserves a generated DOCX" do
    Dir.mktmpdir do |dir|
      path = File.join(dir, "generated.docx")
      build_adapter.convert(minimal_iso_xml(<<~XML), path)
        <sections>
          <clause id="scope"><fmt-title>Scope</fmt-title><p>Round-trip text.</p></clause>
        </sections>
      XML
      differences = described_class.check(path)
      expect(differences).to be_empty, differences.join("\n")
    end
  end
end
