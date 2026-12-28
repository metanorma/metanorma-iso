# frozen_string_literal: true

require_relative "spec_helper"
require "tmpdir"
require "nokogiri"

# Three table shapes that used to lose content: a table nested in a cell, a
# footnote in the table name, and a dl with a footnote inside a cell.
RSpec.describe "table content gaps" do
  let(:adapter) { build_adapter }
  let(:ns) { { "w" => "http://schemas.openxmlformats.org/wordprocessingml/2006/main" } }

  def converted_document(table_xml)
    xml = minimal_iso_xml(<<~INNER)
      <bibdata>
        <docidentifier type="ISO">ISO 1234</docidentifier>
        <title language="en" format="plain">T</title>
        <status><stage>60</stage></status>
      </bibdata>
      <sections><clause id="c1"><title>Scope</title>#{table_xml}</clause></sections>
    INNER
    Dir.mktmpdir do |dir|
      path = File.join(dir, "o.docx")
      adapter.convert(xml, path)
      Nokogiri::XML(Zip::File.open(path) { |z| z.read("word/document.xml") })
    end
  end

  def val(node)
    node&.attribute_with_ns("val", ns["w"])&.value
  end

  context "with a table nested in a cell" do
    let(:doc) do
      converted_document(<<~XML)
        <table id="t1"><thead><tr><th>A</th><th>B</th></tr></thead>
        <tbody><tr><td>outer</td><td>before
          <table id="t2"><tbody><tr><td>inner1</td><td>inner2</td></tr></tbody></table>
        </td></tr></tbody></table>
      XML
    end
    let(:outer) { doc.at_xpath("//w:body/w:tbl", ns) }
    let(:cell) { outer.xpath("w:tr", ns).last.xpath("w:tc", ns).last }

    it "keeps the inner table inside the cell" do
      expect(cell.xpath("w:tbl//w:tc", ns).map(&:text)).to eq(%w[inner1 inner2])
    end

    it "ends the cell with a paragraph, as Word requires" do
      expect(cell.element_children.last.name).to eq("p")
    end

    it "keeps the cell's own text" do
      expect(cell.xpath("w:p", ns).map(&:text).join).to include("before")
    end
  end

  context "with a cell note that starts with a table" do
    def note_cell(content: "Inner", after_note: "")
      converted_document(<<~XML).at_xpath("//w:body/w:tbl/w:tr/w:tc", ns)
        <table id="t5"><fmt-name>Table 1</fmt-name><tbody><tr><td>
          <note id="cn"><table id="t6"><tbody><tr><td>#{content}</td></tr></tbody></table></note>
          #{after_note}
        </td></tr></tbody></table>
      XML
    end

    it "anchors the note and table together on the inner paragraph", :aggregate_failures do
      cell = note_cell
      inner = cell.at_xpath("w:tbl//w:p[w:r/w:t='Inner']", ns)
      expect(inner.xpath("w:bookmarkStart/@w:name", ns).map(&:value)).to contain_exactly("cn", "t6")
      expect(cell.xpath("w:p/w:bookmarkStart", ns)).to be_empty
    end

    it "does not insert a blank paragraph between the note and following text" do
      cell = note_cell(after_note: "<p>After</p>")
      expect(cell.xpath("w:p", ns).map(&:text)).to eq(["After"])
    end

    it "follows the first cell into a further nested table" do
      cell = note_cell(content: "<table><tbody><tr><td>Deep</td></tr></tbody></table>")
      expect(cell.xpath(".//w:p[w:bookmarkStart/@w:name='cn']", ns).map(&:text)).to eq(["Deep"])
    end
  end

  context "with a footnote in the table name" do
    let(:doc) do
      converted_document(<<~XML)
        <table id="t1"><fmt-name><semx element="title" source="_">Caption<fn reference="a"><p>Name note.</p></fn></semx></fmt-name>
        <thead><tr><th>A</th><th>B</th></tr></thead>
        <tbody><tr><td>x</td><td>y</td></tr></tbody></table>
      XML
    end
    let(:tbl) { doc.at_xpath("//w:body/w:tbl", ns) }

    it "puts the label in the caption and no Word footnote anywhere" do
      caption = tbl.xpath("preceding-sibling::w:p", ns).last
      expect(caption.text).to include("Caption")
      expect(caption.xpath(".//w:r[w:rPr/w:vertAlign]", ns).map(&:text)).to eq(["a"])
      expect(doc.xpath("//w:footnoteReference", ns)).to be_empty
    end

    it "puts the body in the last table row" do
      last = tbl.xpath("w:tr", ns).last
      expect(last.xpath("w:tc", ns).size).to eq(1)
      expect(last.text).to eq("a Name note.")
    end
  end

  context "with a dl holding a footnote inside a cell" do
    let(:doc) do
      converted_document(<<~XML)
        <table id="t1"><thead><tr><th>A</th><th>B</th></tr></thead>
        <tbody><tr><td>x</td><td><dl><dt>term</dt><dd><p>def<fn reference="a"><p>Dl note.</p></fn></p></dd></dl></td></tr></tbody></table>
      XML
    end
    let(:tbl) { doc.at_xpath("//w:body/w:tbl", ns) }

    it "keeps the dl text and its label in the cell" do
      cell = tbl.xpath("w:tr", ns)[1].xpath("w:tc", ns).last
      expect(cell.text).to include("term").and include("def")
      expect(cell.xpath(".//w:r[w:rPr/w:vertAlign]", ns).map(&:text)).to eq(["a"])
    end

    it "collects the body in the last table row" do
      last = tbl.xpath("w:tr", ns).last
      expect(last.xpath("w:tc", ns).size).to eq(1)
      expect(last.text).to eq("a Dl note.")
      expect(doc.xpath("//w:footnoteReference", ns)).to be_empty
    end
  end

  context "with two tables side by side in one cell" do
    let(:doc) do
      converted_document(<<~XML)
        <table id="t1"><tbody><tr><td><table id="t2"><tbody><tr><td>one</td></tr></tbody></table><table id="t3"><tbody><tr><td>two</td></tr></tbody></table></td></tr></tbody></table>
      XML
    end

    it "separates them with a paragraph so Word does not fuse them" do
      cell = doc.at_xpath("//w:body/w:tbl/w:tr/w:tc", ns)
      expect(cell.element_children.map(&:name).reject { |n| n == "tcPr" }).to eq(%w[tbl p tbl p])
    end
  end

  context "with a dl of several paragraphs per dd, and an empty dl, in cells" do
    let(:doc) do
      converted_document(<<~XML)
        <table id="t1"><tbody><tr><td><dl><dt>term</dt><dd><p>first</p><p>second</p></dd></dl></td><td><dl></dl></td></tr></tbody></table>
      XML
    end
    let(:cells) { doc.at_xpath("//w:body/w:tbl/w:tr", ns).xpath("w:tc", ns) }

    it "gives each dd paragraph its own paragraph" do
      expect(cells.first.xpath("w:p", ns).map(&:text)).to eq(%w[term first second])
    end

    it "keeps a paragraph in the cell of an empty dl" do
      expect(cells.last.xpath("w:p", ns).size).to eq(1)
    end
  end

  context "with block content inside a dd in a cell" do
    let(:doc) do
      converted_document(<<~XML)
        <table id="t1"><tbody><tr><td><dl>
        <dt>a</dt><dd><p>intro</p><ul><li><p>bullet</p></li></ul></dd>
        <dt>b</dt><dd><ol><li><p>first</p></li></ol></dd>
        <dt>c</dt><dd><dl><dt>nt</dt><dd><p>nd</p></dd></dl></dd>
        </dl></td></tr></tbody></table>
      XML
    end
    let(:cell) { doc.at_xpath("//w:body/w:tbl/w:tr/w:tc", ns) }

    it "keeps the paragraph, list items and nested dl of each dd" do
      expect(cell.xpath("w:p", ns).map(&:text)).to eq(%w[a intro bullet b first c nt nd])
    end

    it "numbers the list items" do
      expect(cell.xpath("w:p[w:pPr/w:numPr]", ns).map(&:text)).to eq(%w[bullet first])
    end
  end

  context "with two different footnotes sharing a reference and no target" do
    let(:doc) do
      converted_document(<<~XML)
        <table id="t1"><tbody><tr><td>x<fn reference="a"><p>First body.</p></fn></td><td>y<fn reference="a"><p>Second body.</p></fn></td></tr></tbody></table>
      XML
    end

    it "keeps both bodies in the table foot" do
      rows = doc.at_xpath("//w:body/w:tbl", ns).xpath("w:tr", ns)
      expect(rows.last.text).to include("First body.").and include("Second body.")
    end
  end

  context "with a table, loose text or a lone dd in a dl inside a cell" do
    def cell_of(cell_xml)
      converted_document(%(<table id="t1"><tbody><tr><td>#{cell_xml}</td></tr></tbody></table>))
        .at_xpath("//w:body/w:tbl/w:tr/w:tc", ns)
    end

    it "ends a cell with a paragraph when its last dd ends in a table" do
      cell = cell_of(<<~XML)
        <dl><dt>a</dt><dd><table id="t2"><tbody><tr><td>inner</td></tr></tbody></table></dd></dl>
      XML
      expect(cell.xpath("w:tbl//w:tc", ns).map(&:text)).to eq(["inner"])
      expect(cell.element_children.last.name).to eq("p")
    end

    it "keeps text that sits beside a list in a dd" do
      cell = cell_of("<dl><dt>a</dt><dd>LOOSE<ul><li><p>b</p></li></ul></dd></dl>")
      expect(cell.xpath("w:p", ns).map(&:text)).to eq(%w[a LOOSE b])
    end

    it "keeps a dd that has no dt" do
      cell = cell_of("<dl><dd><p>orphan</p></dd></dl>")
      expect(cell.xpath("w:p", ns).map(&:text)).to eq(%w[orphan])
    end

    it "ends a cell with a paragraph when an empty list follows its table" do
      cell = cell_of('<table id="t2"><tbody><tr><td>inner</td></tr></tbody></table><ul/>')
      expect(cell.element_children.last.name).to eq("p")
    end

    it "keeps two textless-link footnotes with one label apart" do
      cells = %w[one two].map { |s| %(<td>x<fn reference="a"><p><link target="https://e.com/#{s}"/></p></fn></td>) }
      doc = converted_document(%(<table id="t1"><tbody><tr>#{cells.join}</tr></tbody></table>))
      expect(doc.at_xpath("//w:body/w:tbl", ns).text).to include("https://e.com/one").and include("https://e.com/two")
    end
  end

  context "with a formula and its where-key inside a cell" do
    def formula_cell(before)
      converted_document(<<~XML).at_xpath("//w:body/w:tbl/w:tr/w:tc", ns)
        <table id="t1"><tbody><tr><td>#{before}<formula id="f1"><stem type="MathML"><math xmlns="http://www.w3.org/1998/Math/MathML"><mi>E</mi></math></stem>
        <key><name>Key</name><dl><dt><stem type="MathML"><math xmlns="http://www.w3.org/1998/Math/MathML"><mi>E</mi></math></stem></dt><dd><p>is energy</p></dd></dl></key></formula></td></tr></tbody></table>
      XML
    end

    it "keeps the text of the key definition in the cell" do
      expect(formula_cell("").text).to include("is energy")
    end

    it "keeps it when a paragraph comes before the formula" do
      expect(formula_cell("<p>Correct:</p>").text).to include("is energy")
    end
  end

  # The key row of the Directives Part 2 data-object table.
  context "with a key straight in a cell" do
    let(:cell) do
      converted_document(<<~XML).at_xpath("//w:body/w:tbl/w:tr/w:tc", ns)
        <table id="t1"><tbody><tr><td><key><name>Key</name><p>Data object types:</p><dl>
        <dt>T</dt><dd><p>Transient data objects</p></dd>
        <dt>M/O/C</dt><dd><p>Mandatory, optional or conditional</p></dd>
        </dl></key></td></tr></tbody></table>
      XML
    end

    it "prints the name, paragraph and every dt and dd as cell paragraphs" do
      expect(cell.xpath("w:p", ns).map(&:text)).to eq(
        ["Key", "Data object types:", "T", "Transient data objects",
         "M/O/C", "Mandatory, optional or conditional"],
      )
    end

    it "sets the name in bold" do
      expect(cell.at_xpath("w:p[1]//w:r/w:rPr/w:b", ns)).not_to be_nil
    end
  end
end
