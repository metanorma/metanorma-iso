require "tmpdir"
require "zip"
require_relative "../../scripts/docx-qa/classify"

# The measurement report must split the checker's lumped "paragraphs" type by
# element kind, and say for each missing id whether the DOCX has its text.
RSpec.describe DocxQa do
  def presentation
    <<~XML
      <iso-standard>
        <sections>
          <clause id="c1">
            <fmt-title id="h1"><span class="fmt-caption-label">6.5.1</span><span class="fmt-caption-delim"><tab/></span>Determination</fmt-title>
            <p id="p1">Plain text.</p>
            <ul><li><p id="li1">Item text.</p></li></ul>
            <note id="n1"><p id="np1">Note text.</p></note>
            <dl><dt id="dt1">GHG</dt><dd><p id="dd1">Greenhouse gas</p></dd></dl>
            <sourcecode id="sc1"><fmt-sourcecode>code here</fmt-sourcecode></sourcecode>
            <term id="t1"><fmt-termsource>[SOURCE: x]</fmt-termsource></term>
          </clause>
        </sections>
      </iso-standard>
    XML
  end

  def document
    <<~XML
      <w:document xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main"><w:body>
        <w:p><w:pPr><w:pStyle w:val="Heading3"/></w:pPr><w:r><w:t>Determination</w:t></w:r></w:p>
        <w:p><w:pPr><w:pStyle w:val="ListBullet"/></w:pPr><w:r><w:t>Item text.</w:t></w:r></w:p>
      </w:body></w:document>
    XML
  end

  def report
    { "types" => { "headings" => { "missing_ids" => ["h1"] },
                   "paragraphs" => { "missing_ids" => %w[p1 li1 np1 dt1 sc1 t1] },
                   "math" => { "missing_ids" => [] } } }
  end

  # { id => [type, row, found] }
  subject(:rows) do
    described_class.classify(xml, report, docx)
      .to_h { |type, row, id, *rest| [id, [type, row, rest.last]] }
  end

  let(:dir) { Dir.mktmpdir }
  let(:docx) { File.join(dir, "d.docx") }
  let(:xml) { File.join(dir, "d.presentation.xml") }

  before do
    File.write(xml, presentation)
    Zip::OutputStream.open(docx) do |zip|
      zip.put_next_entry("word/document.xml")
      zip.write document
    end
  end

  after { FileUtils.remove_entry(dir) }

  it "names a heading by its type" do
    expect(rows["h1"].first(2)).to eq %w[headings headings]
  end

  it "keeps a plain paragraph as a paragraph" do
    expect(rows["p1"].first(2)).to eq %w[paragraphs paragraphs]
  end

  it "splits out a list item" do
    expect(rows["li1"].first(2)).to eq ["paragraphs", "list items"]
  end

  it "splits out a note" do
    expect(rows["np1"].first(2)).to eq %w[paragraphs notes]
  end

  it "splits out a definition-list term" do
    expect(rows["dt1"].first(2)).to eq ["paragraphs", "definition-list terms"]
  end

  it "splits out code" do
    expect(rows["sc1"].first(2)).to eq %w[paragraphs code]
  end

  it "splits out a term source" do
    expect(rows["t1"].first(2)).to eq ["paragraphs", "term sources"]
  end

  it "finds a heading in the DOCX without its number" do
    expect(rows["h1"].last).to eq "style=Heading3"
  end

  it "finds a list item in the DOCX by its text" do
    expect(rows["li1"].last).to eq "style=ListBullet"
  end

  it "reports a paragraph the DOCX lacks as not found" do
    expect(rows["p1"].last).to eq "no"
  end
end
