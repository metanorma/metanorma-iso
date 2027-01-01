# frozen_string_literal: true

require_relative "spec_helper"

# metanorma-iso#1728 / card P3-006. The classic converter ran amendments
# with @suppressheadingnumbers (clause titles unnumbered, no TOC) and
# re-enabled numbering inside <amend><newcontent>. The Word clause
# numbers come from the style's numPr, so "unnumbered" is a direct
# numId 0 on the heading paragraph.
RSpec.describe Metanorma::Iso::Docx::AmendmentDoctype do
  let(:adapter) { build_adapter }

  def amendment_xml(doctype)
    minimal_iso_xml(<<~INNER)
      <bibdata>
        <docidentifier primary="true">ISO 17301-1:2016/Amd 1:2017</docidentifier>
        <ext><doctype language="">#{doctype}</doctype><doctype language="en">#{doctype.capitalize}</doctype></ext>
      </bibdata>
      <sections>
        <clause id="c1">
          <title>Scope</title>
          <p>Body.</p>
          <amend id="a1" change="add">
            <description><p>Add the following clause.</p></description>
            <newcontent>
              <clause id="n1"><title>Added clause</title><p>New text.</p></clause>
            </newcontent>
          </amend>
        </clause>
        <clause id="c2"><title>Following</title><p>More.</p></clause>
      </sections>
    INNER
  end

  def paragraphs_titled(pkg, title)
    pkg.document.body.paragraphs.select do |p|
      Array(p.runs).map { |r| run_text(r) }.join.strip == title
    end
  end

  def num_id(para)
    para.properties.numbering_properties&.num_id&.value
  end

  def with_docx(xml, &)
    convert_and_extract(adapter, xml, &)
  end

  %w[amendment technical-corrigendum].each do |doctype|
    context "with doctype #{doctype}" do
      it "omits the table of contents", :aggregate_failures do
        with_docx(amendment_xml(doctype)) do |pkg|
          styles = pkg.document.body.paragraphs.map { |p| para_style_value(p) }
          expect(styles.grep(/\ATOC/)).to be_empty
          expect(styles).not_to include("zzContents")
        end
      end

      it "suppresses heading numbers on clause titles outside amend newcontent", :aggregate_failures do
        with_docx(amendment_xml(doctype)) do |pkg|
          ids = %w[Scope Following].map { |t| num_id(paragraphs_titled(pkg, t).first) }
          expect(ids).to eq([0, 0])
        end
      end

      it "keeps heading numbers inside amend newcontent", :aggregate_failures do
        with_docx(amendment_xml(doctype)) do |pkg|
          para = paragraphs_titled(pkg, "Added clause").first
          expect(para).not_to be_nil
          expect(num_id(para)).to be_nil
        end
      end
    end
  end

  context "with an ordinary doctype" do
    it "keeps the TOC and numbered clause headings", :aggregate_failures do
      with_docx(amendment_xml("international-standard")) do |pkg|
        styles = pkg.document.body.paragraphs.map { |p| para_style_value(p) }
        expect(styles).to include("zzContents")
        expect(num_id(paragraphs_titled(pkg, "Scope").first)).to be_nil
      end
    end
  end

  context "with a flavor that keeps the source's heading numbers" do
    let(:adapter) do
      Class.new(Metanorma::Iso::Docx::Adapter) do
        private

        def amendment_source_numbers?
          true
        end
      end.new
    end

    def numbered_xml
      minimal_iso_xml(<<~INNER)
        <bibdata><ext><doctype language="">amendment</doctype></ext></bibdata>
        <sections>
          <clause id="c1">
            <title>Scope</title>
            <fmt-title><span class="fmt-caption-label"><semx element="autonum" source="c1">2</semx>.</span><span class="fmt-caption-delim"><tab/></span><semx element="title" source="c1">Scope</semx></fmt-title>
            <amend id="a1" change="add">
              <newcontent>
                <clause id="n1" unnumbered="true"><title>Tables</title><p>New text.</p></clause>
              </newcontent>
            </amend>
          </clause>
        </sections>
        <annex id="x1">
          <fmt-title><span class="fmt-caption-label">Annex <semx element="autonum" source="x1">A</semx></span><br/><semx element="title" source="x1">Glossary</semx></fmt-title>
          <p>Terms.</p>
        </annex>
      INNER
    end

    def heading(pkg, text)
      pkg.document.body.paragraphs.find do |p|
        para_style_value(p).to_s.match?(/\AHeading|\AANNEX/) &&
          Array(p.runs).map { |r| run_text(r) }.join.include?(text)
      end
    end

    it "prints the source numbers and turns off Word numbering", :aggregate_failures do
      with_docx(numbered_xml) do |pkg|
        { "Scope" => "2.", "Glossary" => "Annex A" }.each do |title, number|
          para = heading(pkg, title)
          expect(Array(para.runs).map { |r| run_text(r) }.join).to include(number)
          expect(num_id(para)).to eq(0)
        end
      end
    end

    it "leaves an unnumbered newcontent title unnumbered" do
      with_docx(numbered_xml) do |pkg|
        expect(num_id(heading(pkg, "Tables"))).to eq(0)
      end
    end
  end
end
