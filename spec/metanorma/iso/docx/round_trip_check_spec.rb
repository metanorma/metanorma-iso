# frozen_string_literal: true

require_relative "spec_helper"
require "metanorma/iso/docx/round_trip_check"

# rubocop:disable-next RSpec/SpecFilePathFormat
RSpec.describe Metanorma::Iso::Docx::RoundTripCheck do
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
      described_class.check(Metanorma::Iso::Docx::Templates.template_path(:dis))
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

  describe "#compare" do
    def write_paragraph_package(path, inline)
      Zip::File.open(path, create: true) do |zip|
        zip.get_output_stream("word/document.xml") do |entry|
          entry.write(<<~XML)
            <w:document xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main">
              <w:body><w:p><w:r><w:t>Before</w:t>#{inline}<w:t>After</w:t></w:r></w:p></w:body>
            </w:document>
          XML
        end
      end
    end

    def compare_inline(inline)
      Dir.mktmpdir do |dir|
        original, saved = %w[original saved].map { |name| File.join(dir, "#{name}.docx") }
        write_paragraph_package(original, inline)
        write_paragraph_package(saved, "")
        described_class.new.compare(original, saved)
      end
    end

    {
      "line break" => "<w:br/>",
      "tab" => "<w:tab/>",
      "carriage return" => "<w:cr/>",
      "symbol" => '<w:sym w:font="Symbol" w:char="F041"/>',
      "nonbreaking hyphen" => "<w:noBreakHyphen/>",
    }.each do |name, inline|
      it "reports a missing #{name} as a paragraph text difference" do
        expect(compare_inline(inline)).to include(a_string_starting_with("word/document.xml (paragraph text,"))
      end
    end
  end
end
