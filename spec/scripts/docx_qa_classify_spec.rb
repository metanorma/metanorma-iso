require "tmpdir"
require "zip"
require_relative "../../scripts/docx-qa/classify"

# The measurement report must split the checker's lumped "paragraphs" type by
# element kind, and say for each missing id whether the DOCX has its text.
RSpec.describe DocxQa do
  let(:presentation) do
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

  let(:report) do
    ids = %w[p1 li1 np1 dt1 sc1 t1]
    { "types" => { "headings" => { "missing_ids" => ["h1"] },
                   "paragraphs" => { "missing_ids" => ids },
                   "math" => { "missing_ids" => [] } } }
  end

  def with_files
    Dir.mktmpdir do |dir|
      xml = File.join(dir, "d.presentation.xml")
      File.write(xml, presentation)
      docx = File.join(dir, "d.docx")
      Zip::OutputStream.open(docx) do |zip|
        zip.put_next_entry("word/document.xml")
        zip.write <<~XML
          <w:document xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main"><w:body>
            <w:p><w:pPr><w:pStyle w:val="Heading3"/></w:pPr><w:r><w:t>Determination</w:t></w:r></w:p>
            <w:p><w:pPr><w:pStyle w:val="ListBullet"/></w:pPr><w:r><w:t>Item text.</w:t></w:r></w:p>
          </w:body></w:document>
        XML
      end
      yield xml, docx
    end
  end

  it "splits the paragraphs type by the element each id names" do
    with_files do |xml, docx|
      rows = described_class.classify(xml, report, docx)
        .to_h { |type, row, id, *| [id, [type, row]] }
      expect(rows).to include(
        "h1" => %w[headings headings],
        "p1" => %w[paragraphs paragraphs],
        "li1" => ["paragraphs", "list items"],
        "np1" => %w[paragraphs notes],
        "dt1" => ["paragraphs", "definition-list terms"],
        "sc1" => %w[paragraphs code],
        "t1" => ["paragraphs", "term sources"],
      )
    end
  end

  it "says whether the DOCX has the text of a missing id" do
    with_files do |xml, docx|
      found = described_class.classify(xml, report, docx)
        .to_h { |_, _, id, *rest| [id, rest.last] }
      # a heading is looked up without its number: Word numbers it
      expect(found["h1"]).to eq "style=Heading3"
      expect(found["li1"]).to eq "style=ListBullet"
      expect(found["p1"]).to eq "no"
    end
  end
end
