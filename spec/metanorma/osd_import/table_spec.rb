# frozen_string_literal: true

require "tmpdir"
require "isodoc/iso/docx"
require File.expand_path("../../support/osd_docx_builder", __dir__)

RSpec.describe IsoDoc::Iso::Docx::Importer do # rubocop:disable RSpec/SpecFilePathFormat
  subject(:importer) { described_class.new }

  let(:table) { import_table.sections.clause.first.tables.first }
  let(:body_text) do
    [
      ["A"],
      ["1", " air--flow / inlet ", "débit–entrée"],
      ["3", "air-flow; outlet", "débit — sortie"],
    ]
  end

  def import_table
    Dir.mktmpdir do |dir|
      path = File.join(dir, "osd.docx")
      OsdDocxBuilder.write(path, body: document_body)
      importer.import(path)
    end
  end

  def document_body
    <<~XML
      <w:tbl>#{row('Other table')}</w:tbl>
      #{paragraph('Tabletitle', 'Table 1 — Sample terms')}
      <w:tbl>
        #{row('No.', 'English', 'Français / DEUTSCH', style: 'Tableheader0')}
        <w:tr><w:tc><w:tcPr><w:gridSpan w:val="3"/></w:tcPr>#{paragraph('Tablebody', 'A')}</w:tc></w:tr>
        #{row('1', ' air--flow / inlet ', 'débit–entrée')}
        #{row('3', 'air-flow; outlet', 'débit — sortie')}
      </w:tbl>
    XML
  end

  def paragraph(style, text)
    OsdDocxBuilder.paragraph(style, OsdDocxBuilder.text(text))
  end

  def row(*values, style: "Tablebody")
    cells = values.map { |value| "<w:tc>#{paragraph(style, value)}</w:tc>" }.join
    "<w:tr>#{cells}</w:tr>"
  end

  it "keeps the caption and the exact language labels in the header", :aggregate_failures do
    expect(table.name.text).to eq(["Table 1 — Sample terms"])
    expect(table.thead.tr.map { |row| row.th.map { |cell| cell.text.join } })
      .to eq([["No.", "English", "Français / DEUTSCH"]])
  end

  it "preserves the merged heading, entry numbering and punctuation", :aggregate_failures do
    rows = table.tbody.tr.map(&:td)

    expect(rows.map { |row| row.map(&:colspan) }).to eq([[3], [nil, nil, nil], [nil, nil, nil]])
    expect(rows.map { |row| row.map { |cell| cell.text.join } }).to eq(body_text)
  end

  context "with smart tags, several runs and several paragraphs" do
    def document_body
      <<~XML
        #{OsdDocxBuilder.paragraph('Tabletitle', OsdDocxBuilder.text('Table 1 — ') + smart_tag('Terms'))}
        <w:tbl>
          #{row('No.', 'English', style: 'Tableheader0')}
          <w:tr>
            <w:tc>#{paragraph('Tablebody', '7')}</w:tc>
            <w:tc>
              #{OsdDocxBuilder.paragraph('Tablebody', OsdDocxBuilder.text('wind ') + smart_tag('Geneva') +
                                                       OsdDocxBuilder.text(' tunnel'))}
              #{paragraph('Tablebody', 'second line')}
            </w:tc>
          </w:tr>
        </w:tbl>
      XML
    end

    def smart_tag(value)
      %(<w:smartTag w:uri="urn:test" w:element="city">#{OsdDocxBuilder.text(value)}</w:smartTag>)
    end

    it "keeps smart tag text in the caption and in the cells", :aggregate_failures do
      expect(table.name.text).to eq(["Table 1 — Terms"])
      expect(table.tbody.tr.map { |row| row.td.map { |cell| cell.text.join } })
        .to eq([["7", "wind Geneva tunnel\nsecond line"]])
    end
  end
end
