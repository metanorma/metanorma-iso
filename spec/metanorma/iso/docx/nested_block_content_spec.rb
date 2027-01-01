# frozen_string_literal: true

require_relative "spec_helper"

# Blocks held inside quotes, reference sections and boilerplate were
# dropped (metanorma/metanorma#1930).
RSpec.describe Metanorma::Iso::Docx::Adapter do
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

  context "with preface sections, figures and cell notes" do
    let(:xml) do
      minimal_iso_xml(<<~XML)
        <preface>
          <executivesummary id="summary"><title>Executive summary</title><p>Findings</p></executivesummary>
          <clause id="front"><p>Front matter</p></clause>
          <clause id="data"><table id="values"><tbody><tr><td>Values</td></tr></tbody></table></clause>
          <clause id="empty"/>
          <acknowledgements id="thanks"><fmt-title>Credits</fmt-title><p>Contributors</p></acknowledgements>
          <introduction id="intro"><p>Background</p></introduction>
        </preface>
        <sections><clause id="body">
          <p>Body text</p>
          <figure id="steps">
            <p>Start</p>
            <ul><li><p>Inputs</p></li></ul>
            <p>Process</p>
            <ol><li><p>Compute</p></li></ol>
            <note id="detail"><fmt-name>NOTE</fmt-name><p>Details</p>
              <ol><li><p>Check</p></li></ol>
              <ul><li><p>Report</p></li></ul>
              <p>End</p>
            </note>
          </figure>
          <table id="_internal" anchor="results"><tbody><tr><td>
            <p>Result</p>
            <note id="cell"><p>Comment</p><p>Continuation</p></note>
            <note id="single"><p>Remark</p></note>
            <note id="list"><ul><li><p>Item</p></li></ul></note>
            <figure id="nested"><p>Diagram</p></figure>
          </td></tr></tbody></table>
        </clause></sections>
      XML
    end

    let(:document) { Nokogiri::XML(document_xml(xml)) }
    let(:paragraphs) { document.xpath("//w:p") }
    let(:bookmark_texts) do
      {
        "summary" => "Executive summary", "front" => "Front matter", "thanks" => "Credits",
        "data" => "Values", "values" => "Values", "empty" => "",
        "intro" => "Background", "body" => "Body text", "steps" => "Start",
        "detail" => "NOTEDetails", "results" => "Result", "cell" => "Comment",
        "single" => "Remark", "list" => "Item", "nested" => "Diagram"
      }
    end

    def texts(nodes)
      nodes.map { |p| p.xpath(".//w:t").map(&:text).join }
    end

    it "keeps both extra preface sections in source order, each once" do
      markers = ["Executive summary", "Findings", "Front matter", "Credits", "Contributors", "Background"]
      expect(texts(paragraphs).select { |text| markers.include?(text) }).to eq(markers)
    end

    it "keeps figure paragraphs and list items in order, including the note", :aggregate_failures do
      markers = %w[Start Inputs Process Compute NOTEDetails Check Report End]
      expect(texts(paragraphs).select { |text| markers.include?(text) }).to eq(markers)
      expect(texts(document.xpath("//w:p[w:pPr/w:numPr]"))).to include("Inputs", "Compute", "Check", "Report")
      expect(texts(document.xpath("//w:p[w:pPr/w:pStyle/@w:val='Figurenote']"))).to eq(%w[NOTEDetails End])
    end

    it "anchors untitled sections, uncaptioned blocks and cell notes once at their content", :aggregate_failures do
      bookmark_texts.each do |name, text|
        starts = document.xpath("//w:bookmarkStart[@w:name='#{name}']")
        expect(texts(starts.map(&:parent))).to eq([text]), name
      end
      expect(document.xpath("//w:bookmarkStart/@w:name").map(&:value)).not_to include("_internal")
    end

    it "closes every bookmark" do
      expect(document.xpath("//w:bookmarkEnd/@w:id").map(&:value))
        .to match_array(document.xpath("//w:bookmarkStart/@w:id").map(&:value))
    end
  end
end
