# frozen_string_literal: true

require_relative "../../metanorma/iso/docx/spec_helper"
require "tmpdir"

# The task keeps this regression at the ISO-specific spec path.
RSpec.describe Metanorma::Iso::Docx::Adapter do # rubocop:disable RSpec/SpecFilePathFormat
  let(:presentation_xml) do
    clauses = 5.downto(1).reduce("") do |children, level|
      number = Array.new(level, "1").join(".")
      <<~XML
        <clause id="untitled_#{level}" inline-header="true">
          <fmt-title depth="#{level}"><span class="fmt-caption-label"><semx element="autonum">#{number}</semx></span><span class="fmt-caption-delim"><tab/></span></fmt-title>
          <p>Body at level #{level}.</p>
          #{children}
        </clause>
      XML
    end
    links = (1..5).map do |level|
      %(<semx element="xref"><fmt-xref target="untitled_#{level}">Clause #{Array.new(level, '1').join('.')}</fmt-xref></semx>)
    end.join("; ")
    minimal_iso_xml("<sections>#{clauses}<clause id='links'><p>#{links}</p></clause></sections>")
  end

  let(:document) do
    Dir.mktmpdir do |dir|
      path = File.join(dir, "untitled.docx")
      build_adapter.convert(presentation_xml, path)
      extract_docx(path) { |doc, _ns| doc }
    end
  end
  let(:ns) { { "w" => "http://schemas.openxmlformats.org/wordprocessingml/2006/main" } }

  def check_number_and_bookmark(level)
    number = Array.new(level, "1").join(".")
    bookmarks = document.xpath("//w:bookmarkStart[@w:name='untitled_#{level}']", ns)
    expect(bookmarks.size).to eq(1)
    bookmark = bookmarks.first
    para = bookmark.parent
    expect(para.name).to eq("p")
    expect(para.xpath(".//w:t", ns).map(&:text).join)
      .to eq("#{number}Body at level #{level}.")
    expect(bookmark.next_element.xpath(".//w:t", ns).map(&:text).join).to eq(number)
    expect(para.at_xpath("w:bookmarkEnd[@w:id='#{bookmark['w:id']}']", ns)).not_to be_nil
  end

  (1..5).each do |level|
    it "keeps the level #{level} number and bookmark in the body without a heading",
       :aggregate_failures do
      check_number_and_bookmark(level)
      expect(document.xpath("//w:hyperlink[@w:anchor='untitled_#{level}']", ns).size).to eq(1)
      expect(document.xpath("//w:pStyle[starts-with(@w:val, 'Heading')]", ns)).to be_empty
    end
  end

  context "with presentation label metadata" do
    let(:presentation_xml) do
      super().gsub("<fmt-title", "<fmt-xref-label>Metadata label</fmt-xref-label><fmt-title")
        .gsub(/<p>Body at level (\d)\.<\/p>/) do
          level = Regexp.last_match(1)
          "<p><strong>Body</strong> at level #{level}.</p><p>Second at level #{level}.</p>"
        end
    end

    def check_formatted_body(level)
      para = document.at_xpath("//w:bookmarkStart[@w:name='untitled_#{level}']/..", ns)
      expect(para.at_xpath("w:r[w:t='Body']/w:rPr/w:b", ns)).not_to be_nil
      expect(para.next_element.xpath(".//w:t", ns).map(&:text).join)
        .to eq("Second at level #{level}.")
    end

    (1..5).each do |level|
      it "keeps the level #{level} number with the formatted first paragraph",
         :aggregate_failures do
        check_number_and_bookmark(level)
        check_formatted_body(level)
        expect(document.xpath("//w:pStyle[starts-with(@w:val, 'Heading')]", ns)).to be_empty
        expect(document.xpath("//w:t", ns).map(&:text).join).not_to include("Metadata label")
      end
    end

    context "when a list precedes the first paragraph" do
      let(:presentation_xml) do
        super().gsub("<p><strong>Body</strong>", "<ul><li><p>List item.</p></li></ul><p><strong>Body</strong>")
      end

      def check_list_fallback(level)
        number = Array.new(level, "1").join(".")
        para = document.at_xpath("//w:bookmarkStart[@w:name='untitled_#{level}']/..", ns)
        expect(para.xpath(".//w:t", ns).map(&:text).join).to eq(number)
        expect(para.next_element.xpath(".//w:t", ns).map(&:text).join).to eq("List item.")
        expect(para.next_element.next_element.xpath(".//w:t", ns).map(&:text).join)
          .to eq("Body at level #{level}.")
      end

      it "keeps the number and bookmark in a separate paragraph before the list",
         :aggregate_failures do
        (1..5).each { |level| check_list_fallback(level) }
        expect(document.xpath("//w:bookmarkStart[starts-with(@w:name, 'untitled_')]", ns).size).to eq(5)
      end
    end
  end
end
