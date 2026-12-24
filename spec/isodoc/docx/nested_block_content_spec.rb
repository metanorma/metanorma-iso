# frozen_string_literal: true

require_relative "spec_helper"

# Blocks held inside quotes, reference sections and boilerplate were
# dropped (metanorma/metanorma#1930).
RSpec.describe IsoDoc::Iso::Docx::Adapter do
  let(:adapter) { build_adapter }

  def table(cell)
    "<table><tbody><tr><td>#{cell}</td></tr></tbody></table>"
  end

  def document_xml(xml)
    Dir.mktmpdir do |dir|
      path = File.join(dir, "o.docx")
      adapter.convert(xml, path)
      Zip::File.open(path) { |zip| zip.read("word/document.xml") }
    end
  end

  it "renders the lists, table and formula of a quote in source order" do
    xml = minimal_iso_xml(<<~INNER)
      <sections><clause id="c1"><title>Scope</title>
        <quote id="q1">
          <p>QuoteStart</p>
          <dl><dt>QuoteTerm</dt><dd><p>QuoteMeaning</p></dd></dl>
          <ul><li><p>QuoteBullet</p></li></ul>
          <ol><li><p>QuoteStep</p></li></ol>
          #{table('QuoteCell')}
          <formula id="f1"><stem type="MathML"><math xmlns="http://www.w3.org/1998/Math/MathML"><mi>QuoteSymbol</mi></math></stem></formula>
          <p>QuoteEnd</p>
        </quote>
      </clause></sections>
    INNER

    expect(document_xml(xml)).to match(
      /QuoteStart.*QuoteTerm.*QuoteMeaning.*QuoteBullet.*QuoteStep.*QuoteCell.*QuoteSymbol.*QuoteEnd/m,
    )
  end

  it "renders a quote in a reference section" do
    xml = minimal_iso_xml(<<~INNER)
      <sections><references id="r1" normative="true"><title>Normative references</title>
        <p>Change the following reference.</p>
        <quote><p>QuotedReference</p></quote>
      </references></sections>
    INNER

    expect(document_xml(xml)).to include("QuotedReference")
  end

  it "renders a table in the copyright statement in source order" do
    xml = minimal_iso_xml(<<~INNER)
      <boilerplate><copyright-statement><clause>
        <p>BeforeTable</p>
        #{table('IsbnCell')}
        <p>AfterTable</p>
      </clause></copyright-statement></boilerplate>
      <sections><clause id="c1"><title>Scope</title><p>Body.</p></clause></sections>
    INNER

    expect(document_xml(xml))
      .to match(/BeforeTable.*<w:tbl>.*IsbnCell.*AfterTable/m)
  end
end
