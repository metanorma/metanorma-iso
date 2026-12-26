# frozen_string_literal: true

require_relative "spec_helper"

# Card P3-004, task 2.25 (public part): the STS the converter writes for the
# public end-to-end inputs validates against the NISO STS extended XSDs that
# the sts gem ships under reference-docs/.
#
# The gem's 1.0 XSD predates the two NISO STS 1.2 declarations the converter
# carries — <processing-meta> (Guidelines ed 2.1, 4.3.2) and
# @dtd-version="1.2" — so validating against it needs both set aside, and
# their two known differences are stated. The 1.2 XSD (ANSI/NISO
# Z39.102-2022) takes the document as written.
RSpec.describe "STS output against the NISO STS XSD", :aggregate_failures do # rubocop:disable RSpec/DescribeClass
  def xsd_path(version)
    File.join(Gem.loaded_specs.fetch("sts").full_gem_path,
              "reference-docs", "NISO-STS-extended-#{version}-MathML3-XSD",
              "NISO-STS-extended-1-mathml3.xsd")
  end

  def schema_for(version)
    path = xsd_path(version)
    Moxml.new(:leptris).xsd_file(path) if File.file?(path)
  end

  let(:schema) { schema_for("1") }
  let(:schema_1_2) { schema_for("1-2") }

  def sts_for(fixture)
    Metanorma::Iso::Sts.convert(File.read(FIXTURES_ROOT.join(fixture)))
  end

  def without_1_2_declarations(xml)
    moxml_tree(xml).tap do |d|
      d.at_xpath("/standard/processing-meta")&.remove
      d.at_xpath("/standard")["dtd-version"] = "1.0"
    end
  end

  {
    "ISO 8601-1-style document" => "sts_e2e/calendar_notation_e2e_a.input.xml",
    "amendment document" => "sts_e2e_b/widget_amd.xml",
  }.each do |label, fixture|
    context "with the #{label}" do
      let(:sts) { sts_for(fixture) }

      it "is valid apart from the two NISO STS 1.2 declarations" do
        errors = schema.validate(sts)
        messages = errors.map(&:message)
        expect(messages.join("\n")).to match(/processing-meta/)
        expect(messages.join("\n")).to match(/dtd-version/)
        expect(errors.size).to eq(2)
      end

      it "is valid against the NISO STS 1.2 schema" do
        skip "the sts gem ships the NISO STS 1.2 XSD from its next release" unless schema_1_2

        expect(schema_1_2.validate(sts).map(&:message)).to eq([])
      end

      it "is valid once the 1.2 declarations are set aside" do
        errors = schema.validate(without_1_2_declarations(sts))
        expect(errors.map(&:message)).to eq([])
      end

      it "makes the schema reject a corrupted copy" do
        doc = without_1_2_declarations(sts)
        doc.at_xpath("//body/sec/p | //body/sec/title")
          .add_next_sibling("<not-an-sts-element/>")
        expect(schema.validate(doc)).not_to be_empty
      end
    end
  end
end
