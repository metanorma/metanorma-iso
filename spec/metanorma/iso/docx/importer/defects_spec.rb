# frozen_string_literal: true

require "tmpdir"
require "zip"
require "metanorma/iso/docx"
require File.expand_path("../../../../support/osd_docx_builder", __dir__)

RSpec.describe Metanorma::Iso::Docx::Importer::Defects do # rubocop:disable RSpec/SpecFilePathFormat
  let(:log) { Metanorma::Utils::Log.new }
  let(:document) { import }
  let(:table) { document.sections.clause.first.tables.first }

  # Synthetic Table 1 carrying every known OSD defect, typos included.
  def body_text
    [
      ["1", "concen- tration", "concentration", "Gas-gemisches"],
      ["2", "absorption /", "absorption", "atmosphärische absorption"],
      ["3", "state equation; gas law", "équation d'état/loi", "Zustandsgieichung"],
      ["4", "air flow; airflow", "débit, flux", "Luftstrom"],
      ["5", "wind; breeze", "vent", "Wind"],
    ]
  end

  def header_text
    ["No.", "English", "French", "German"]
  end

  def custom_xml
    []
  end

  def import
    Dir.mktmpdir do |dir|
      path = File.join(dir, "osd.docx")
      OsdDocxBuilder.write(path, body: document_body)
      add_custom_xml(path)
      Metanorma::Iso::Docx::Importer.new(log: log).import(path)
    end
  end

  def document_body
    <<~XML
      #{paragraph('Tabletitle', 'Table 1 — Synthetic terms')}
      <w:tbl>
        #{row(*header_text, style: 'Tableheader0')}
        #{body_text.map { |values| row(*values) }.join}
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

  def add_custom_xml(path)
    Zip::File.open(path) do |zip|
      custom_xml.each.with_index(1) do |uris, index|
        zip.get_output_stream("customXml/item#{index}.xml") { |io| io.write("<root/>") }
        zip.get_output_stream("customXml/itemProps#{index}.xml") { |io| io.write(item_props(index, uris)) }
      end
    end
  end

  def item_props(index, uris)
    refs = uris.map { |uri| Uniword::Customxml::SchemaRef.new(uri: uri) }
    Uniword::Customxml::DataStoreItem.new(
      item_id: format("{00000000-0000-0000-0000-%012d}", index),
      schema_refs: Uniword::Customxml::SchemaRefs.new(refs: refs),
    ).to_xml
  end

  def cell_texts(rows)
    rows.map { |row| (Array(row.th) + Array(row.td)).map { |cell| cell.text.join } }
  end

  # [location, message] pairs logged under +key+, after the import.
  def warnings(key = nil)
    document
    log.messages.filter_map do |entry|
      [entry[:location], entry[:error]] if key.nil? || entry[:error_id].to_s == key
    end
  end

  it "leaves the imported text unchanged, typos included", :aggregate_failures do
    expect(cell_texts(table.thead.tr)).to eq([header_text])
    expect(cell_texts(table.tbody.tr)).to eq(body_text)
  end

  it "flags frozen line-break hyphens with their location" do
    expect(warnings("OSD_1")).to eq(
      [["Table 1, row 1, column 2", "frozen line-break hyphen kept as written: 'concen- tration'"],
       ["Table 1, row 1, column 4", "frozen line-break hyphen kept as written: 'Gas-gemisches'"]],
    )
  end

  it "flags a stray trailing ' /' separator" do
    expect(warnings("OSD_2")).to eq(
      [["Table 1, row 2, column 2", "stray trailing ' /' separator kept as written: 'absorption /'"]],
    )
  end

  it "flags anglicized language names in the table header" do
    expect(warnings("OSD_3")).to eq(
      [["Table 1, header, column 3", "language name French is in English; the native name is Français"],
       ["Table 1, header, column 4", "language name German is in English; the native name is Deutsch"]],
    )
  end

  it "flags synonym separators that differ from the table's usual one" do
    expect(warnings("OSD_4")).to eq(
      [["Table 1, row 3, column 3", "synonym separator '/' differs from the table's usual '; ': 'équation d'état/loi'"],
       ["Table 1, row 4, column 3", "synonym separator ',' differs from the table's usual '; ': 'débit, flux'"]],
    )
  end

  it "logs no warning for the typos" do
    expect(warnings.map(&:first)).not_to include("Table 1, row 2, column 4", "Table 1, row 3, column 4")
  end

  context "with duplicated customXml items" do
    def custom_xml
      typefi = "http://www.typefi.com"
      bibliography = "http://schemas.openxmlformats.org/officeDocument/2006/bibliography"
      forms = "http://schemas.microsoft.com/sharepoint/v3/contenttype/forms"
      [[bibliography, typefi], [forms, typefi], [typefi, bibliography], [forms, typefi]]
    end

    it "imports the text unchanged" do
      expect(cell_texts(table.tbody.tr)).to eq(body_text)
    end

    it "flags each duplicate once" do
      expect(warnings("OSD_5")).to eq(
        [["customXml/item3.xml", "duplicated customXml item 3 ignored (same kind as item 1)"],
         ["customXml/item4.xml", "duplicated customXml item 4 ignored (same kind as item 2)"]],
      )
    end
  end

  context "without defects" do
    def header_text
      ["No.", "English", "Français", "Deutsch"]
    end

    def body_text
      [%w[1 wind vent Wind]]
    end

    it "logs nothing" do
      expect(warnings).to be_empty
    end
  end
end
