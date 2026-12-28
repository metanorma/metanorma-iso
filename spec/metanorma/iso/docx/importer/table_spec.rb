# frozen_string_literal: true

require "tmpdir"
require "metanorma/iso/docx"
require File.expand_path("../../../../support/osd_docx_builder", __dir__)

RSpec.describe Metanorma::Iso::Docx::Importer do # rubocop:disable RSpec/SpecFilePathFormat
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

  context "with special characters and tracked changes in cells" do
    def document_body
      <<~XML
        <w:tbl>
          #{row('No.', 'English', 'Français', 'Symbol', 'Revised', style: 'Tableheader0')}
          <w:tr>
            #{cell('<w:r><w:t>a</w:t><w:tab/><w:t>b</w:t><w:br/><w:t>c</w:t></w:r>')}
            #{cell('<w:r><w:t>air</w:t><w:noBreakHyphen/><w:t>flow</w:t></w:r>')}
            #{cell('<w:r><w:t>dé</w:t><w:softHyphen/><w:t>bit</w:t></w:r>')}
            #{cell('<w:r><w:t>a</w:t><w:sym w:font="Symbol" w:char="F0B0"/></w:r>')}
            #{cell('<w:ins w:id="1" w:author="a"><w:r><w:t>new</w:t></w:r></w:ins>' \
                   '<w:del w:id="2" w:author="a"><w:r><w:delText>old</w:delText></w:r></w:del>')}
          </w:tr>
        </w:tbl>
      XML
    end

    def cell(runs)
      "<w:tc>#{OsdDocxBuilder.paragraph('Tablebody', runs)}</w:tc>"
    end

    let(:cells) { table.tbody.tr.first.td.map { |cell| cell.text.join } }

    it "keeps tabs, breaks, hyphens and symbols in place" do
      expect(cells.first(4)).to eq(["a\tb\nc", "air\u2011flow", "dé\u00ADbit", "a\uF0B0"])
    end

    it "keeps inserted and deleted text as paragraph marks", :aggregate_failures do
      paragraph = table.tbody.tr.first.td.last.p.first
      expect(paragraph.add.first.text).to eq(["new"])
      expect(paragraph.del.first.text).to eq(["old"])
    end
  end

  context "with a tracked move and a cell-level content control" do
    def document_body
      <<~XML
        <w:tbl>
          #{row('No.', 'English', style: 'Tableheader0')}
          <w:tr>
            <w:tc>#{paragraph('Tablebody', '1')}</w:tc>
            <w:tc>#{OsdDocxBuilder.paragraph('Tablebody', move_to('moved'))}</w:tc>
          </w:tr>
          <w:tr>
            <w:tc>#{paragraph('Tablebody', '2')}</w:tc>
            <w:sdt><w:sdtContent><w:tc>#{paragraph('Tablebody', 'x')}</w:tc></w:sdtContent></w:sdt>
          </w:tr>
        </w:tbl>
      XML
    end

    def move_to(value)
      %(<w:moveTo w:id="3" w:author="a">#{OsdDocxBuilder.text(value)}</w:moveTo>)
    end

    let(:rows) { table.tbody.tr.map { |row| row.td.map { |cell| cell.text.join } } }

    it "keeps text moved into a cell as an insertion mark" do
      paragraph = table.tbody.tr.first.td.last.p.first
      expect(paragraph.add.first.text).to eq(["moved"])
    end

    it "keeps a cell wrapped in a content control, in place" do
      expect(rows.last).to eq(%w[2 x])
    end
  end
end
