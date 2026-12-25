# frozen_string_literal: true

require_relative "../spec_helper"

RSpec.describe Metanorma::Iso::Docx::Renderers::FigureRenderer do
  let(:adapter) { build_adapter }

  let(:subfigure_xml) do
    tiny_png = "data:image/png;base64,iVBORw0KGgoAAAANSUhEUgAAAAEAAAABAQMAAAAl21bKAAAAA1BMVEUAAACnej3aAAAAAXRSTlMAQObYZgAAAA9JREFUCNdj+M+ABf3HCwEACJ8FL0AAAAAASUVORK5CYII="
    subfigures = %w[a b c].map do |label|
      <<~XML
        <figure id="fig-#{label}">
          <fmt-name>#{label})</fmt-name>
          <image src="#{tiny_png}" width="100" height="100"/>
        </figure>
      XML
    end.join
    minimal_iso_xml(<<~XML)
      <sections><clause id="c1"><title>Scope</title>
        <figure id="fig"><fmt-name>Figure 1</fmt-name>
          #{subfigures}
        </figure>
      </clause></sections>
    XML
  end

  let(:subfigure_image_counts) do
    Dir.mktmpdir do |dir|
      path = File.join(dir, "output.docx")
      adapter.convert(subfigure_xml, path)
      Zip::File.open(path) do |zip|
        document = Nokogiri::XML(zip.read("word/document.xml"))
        relationships = Nokogiri::XML(zip.read("word/_rels/document.xml.rels"))
        embeds = document.xpath(
          "//a:blip/@r:embed",
          "a" => "http://schemas.openxmlformats.org/drawingml/2006/main",
          "r" => "http://schemas.openxmlformats.org/officeDocument/2006/relationships",
        ).map(&:value)
        targets = embeds.map do |id|
          relationships.at_xpath("//*[@Id='#{id}']")["Target"]
        end

        parts = targets.uniq.count do |target|
          zip.find_entry("word/#{target}")
        end
        { placements: embeds.size, parts: parts }
      end
    end
  end

  it "packages one image part for each subfigure a/b/c" do
    expect(subfigure_image_counts).to eq(placements: 3, parts: 3)
  end

  it "renders figure name with Figuretitle style" do
    xml = minimal_iso_xml(<<~INNER)
      <sections>
        <clause id="c1">
          <title>Scope</title>
          <figure id="f1">
            <name>Figure 1 — Sample</name>
            <image src="spec/fixtures/dummy.png" mimetype="image/png" height="100" width="100"/>
          </figure>
        </clause>
      </sections>
    INNER

    convert_and_extract(adapter, xml) do |pkg|
      styles = pkg.document.body.paragraphs.map { |p| para_style_value(p) }

      expect(styles).to include("Figuretitle"),
        "figure name should use Figuretitle, got: #{styles.inspect}"
    end
  end

  it "renders figure notes with Figurenote style (not generic Noteindent)" do
    xml = minimal_iso_xml(<<~INNER)
      <sections>
        <clause id="c1">
          <title>Scope</title>
          <figure id="f1">
            <name>Figure 1 — Sample</name>
            <note id="fnote1"><p>Source: own elaboration.</p></note>
          </figure>
        </clause>
      </sections>
    INNER

    convert_and_extract(adapter, xml) do |pkg|
      styles = pkg.document.body.paragraphs.map { |p| para_style_value(p) }

      expect(styles).to include("Figurenote"),
        "figure note should use Figurenote, got: #{styles.inspect}"
    end
  end

  # Presentation XML keeps the semantic <stem> and adds an <fmt-stem> twin
  # inside the caption's <semx>; the caption must show the stem once, as an
  # inline OMML equation (Word supports OMML in captions).
  def caption_stem_xml
    '<stem id="s1" type="MathML"><math xmlns="http://www.w3.org/1998/Math/MathML"><mrow><mn>80</mn><mo rspace="thickmathspace">&#x2062;</mo><mrow xref="U_km"><mstyle mathvariant="normal"><mi>km</mi></mstyle></mrow></mrow></math><asciimath>80 "unitsml(km)"</asciimath></stem>' \
      '<fmt-stem type="MathML"><semx element="stem" source="s1"><math xmlns="http://www.w3.org/1998/Math/MathML"><mrow><mn>80</mn><mo rspace="thickmathspace">&#x2062;</mo><mrow xref="U_km"><mstyle mathvariant="normal"><mi>km</mi></mstyle></mrow></mrow></math><asciimath>80 "unitsml(km)"</asciimath></semx></fmt-stem>'
  end

  it "keeps a stem inside the figure caption, once, as OMML" do
    name = "<fmt-name><semx element=\"name\">Fig #{caption_stem_xml}</semx></fmt-name>"
    xml = minimal_iso_xml("<sections><clause id=\"c1\"><title>Scope</title><figure id=\"f1\">%s</figure></clause></sections>" % name)
    convert_and_extract(adapter, xml) do |pkg|
      para = pkg.document.body.paragraphs.find { |x| para_style_value(x) == "Figuretitle" }
      omaths = Nokogiri::XML(para.to_xml).xpath("//m:oMath", "m" => "http://schemas.openxmlformats.org/officeDocument/2006/math")
      text = para.runs.map { |r| run_text(r) }.join
      expect([text, omaths.map { |m| m.xpath(".//m:t", "m" => "http://schemas.openxmlformats.org/officeDocument/2006/math").map(&:text) }])
        .to eq(["Fig ", [["80", "\u2004", "km"]]]) # thickmathspace renders as U+2004
    end
  end

  def key_xml
    minimal_iso_xml(<<~INNER)
      <sections><clause id="c1"><title>Scope</title>
        <figure id="f1"><name>Figure 1</name>
          <key><name>Key</name><dl><dt>X</dt><dd><p>the x axis</p></dd></dl></key>
        </figure>
      </clause></sections>
    INNER
  end

  it "renders the figure key's name as a bold paragraph before its entries" do
    convert_and_extract(adapter, key_xml) do |pkg|
      texts = pkg.document.body.paragraphs.map { |x| x.runs.map { |r| run_text(r) }.join }

      expect(texts.each_cons(2)).to include(%w[Key X])
    end
  end

  # A <dl> straight under a figure (no <key> wrapper) parses into the
  # collection FigureBlock#dl; each list's dt/dd must reach the DOCX.
  def bare_dl_figure_xml(lists)
    minimal_iso_xml(<<~INNER)
      <sections><clause id="c1"><title>Scope</title>
        <figure id="f1"><name>Figure 1</name>
          <note id="fn1"><p>NOTE TEXT</p></note>
          #{lists}
        </figure>
      </clause></sections>
    INNER
  end

  def key_paragraphs(xml)
    key_styles = %w[KeyTitle KeyText]
    convert_and_extract(adapter, xml) do |pkg|
      pkg.document.body.paragraphs
        .select { |x| key_styles.include?(para_style_value(x)) }
        .map { |x| [para_style_value(x), x.runs.map { |r| run_text(r) }.join] }
    end
  end

  it "keeps a bare figure dl after the notes as KeyTitle/KeyText pairs" do
    xml = bare_dl_figure_xml("<dl><dt>A</dt><dd><p>alpha axis</p></dd></dl>")

    expect(key_paragraphs(xml)).to eq([%w[KeyTitle A], ["KeyText", "alpha axis"]])
  end

  it "keeps every entry of several bare figure dl children" do
    lists = "<dl><dt>A</dt><dd><p>alpha axis</p></dd></dl><dl><dt>B</dt><dd>beta axis</dd></dl>"
    expected = [%w[KeyTitle A], ["KeyText", "alpha axis"], %w[KeyTitle B], ["KeyText", "beta axis"]]

    expect(key_paragraphs(bare_dl_figure_xml(lists))).to eq(expected)
  end

  # The presentation stage moves a figure footnote into the key: the dt holds
  # the footnote mark, the dd a <fmt-fn-body> with the footnote's paragraph.
  def footnote_key_figure_xml
    bare_dl_figure_xml(<<~DL)
      <key><name>Key</name><dl>
        <dt><p><fmt-fn-label><sup>a</sup></fmt-fn-label></p></dt>
        <dd><fmt-fn-body id="fb1" reference="a"><semx element="fn" source="fn9"><p id="fp1">FOOTNOTE BODY TEXT</p></semx></fmt-fn-body></dd>
        <dt>P</dt><dd><p>point of the curve</p></dd>
      </dl></key>
    DL
  end

  it "keeps the footnote body of a figure key as KeyText" do
    expect(key_paragraphs(footnote_key_figure_xml).map(&:last))
      .to include("FOOTNOTE BODY TEXT")
  end

  it "keeps the other entries of a key that has a footnote" do
    expect(key_paragraphs(footnote_key_figure_xml).map(&:last))
      .to include("point of the curve")
  end
end
