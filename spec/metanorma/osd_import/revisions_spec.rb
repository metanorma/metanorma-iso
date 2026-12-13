# frozen_string_literal: true

require "tmpdir"
require "isodoc/iso/docx"
require File.expand_path("../../support/osd_docx_builder", __dir__)

RSpec.describe IsoDoc::Iso::Docx::Importer do # rubocop:disable RSpec/SpecFilePathFormat
  subject(:document) do
    Dir.mktmpdir do |dir|
      path = File.join(dir, "revisions.docx")
      OsdDocxBuilder.write(path, body: body)
      described_class.new.import(path)
    end
  end

  let(:date) { "2026-12-09T14:30:00+05:00" }
  let(:clause) { document.sections.clause.first }
  let(:body) do
    <<~XML
      #{OsdDocxBuilder.paragraph('Body', OsdDocxBuilder.text('Before ') + changes + OsdDocxBuilder.text(' after'))}
      <w:tbl>
        <w:tr><w:tc>#{OsdDocxBuilder.paragraph('Tableheader0', OsdDocxBuilder.text('Term'))}</w:tc></w:tr>
        <w:tr><w:tc>#{OsdDocxBuilder.paragraph('Tablebody', changes)}</w:tc></w:tr>
      </w:tbl>
    XML
  end

  def changes
    <<~XML
      #{revision('ins', 1, 'new')}
      #{revision('del', 2, 'old', text_tag: 'delText')}
      <w:moveFromRangeStart w:id="3" w:name="move-example"/>
      #{revision('moveFrom', 4, 'moved', text_tag: 'delText')}
      <w:moveFromRangeEnd w:id="3"/>
      <w:moveToRangeStart w:id="5" w:name="move-example"/>
      #{revision('moveTo', 6, 'moved')}
      <w:moveToRangeEnd w:id="5"/>
    XML
  end

  def revision(tag, id, text, text_tag: "t")
    %(<w:#{tag} w:id="#{id}" w:author="Synthetic Editor" w:date="#{date}">) +
      "<w:r><w:#{text_tag}>#{text}</w:#{text_tag}></w:r></w:#{tag}>"
  end

  def mark_details(mark)
    metadata = mark.contrib_metadata.fetch(0)
    [mark.class, mark.text.join, mark.original_id, metadata.date_time,
     metadata.contributor.person.name.completename.value.join]
  end

  def expect_marks(paragraph)
    add = Metanorma::Document::Elements::Add
    del = Metanorma::Document::Elements::Del
    expect([*paragraph.add, *paragraph.del].map { |mark| mark_details(mark) }).to eq([
                                                                                       [add, "new", nil, date, "Synthetic Editor"],
                                                                                       [add, "moved", "move-example", date, "Synthetic Editor"],
                                                                                       [del, "old", nil, date, "Synthetic Editor"],
                                                                                       [del, "moved", "move-example", date, "Synthetic Editor"],
                                                                                     ])
  end

  it "preserves body revisions, metadata and inline order", :aggregate_failures do
    paragraph = clause.paragraphs.fetch(0)
    expect(paragraph.text).to eq(["Before ", " after"])
    parsed = paragraph.class.from_xml(paragraph.to_xml)
    expect(parsed.element_order.map(&:name)).to eq(%w[text add del del add text])
    expect_marks(parsed)
  end

  it "preserves all four revisions and their metadata inside a table paragraph" do
    paragraph = clause.tables.first.tbody.tr.first.td.first.p.fetch(0)
    expect_marks(paragraph)
  end
end
