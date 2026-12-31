# frozen_string_literal: true

require_relative "spec_helper"
require "asciidoctor"
require "metanorma-iso"

# stem:[0] reaches the presentation XML as a semantic <stem> (MathML plus
# the asciimath copy) beside a <fmt-stem> twin carrying the formatted
# digits ("101 325": ISO digit grouping). A bare-number stem renders as
# plain text in the Word cell, once, from the stem models — no XML
# pre-pass touches the input.
RSpec.describe "DOCX number-only stems in table cells", type: :feature do
  let(:presxml) do
    adoc = <<~ADOC
      = Document title
      Author
      :docfile: test.adoc
      :nodoc:
      :novalid:
      :no-isobib:

      == Clause

      |===
      | stem:[0] | stem:[101325]
      |===
    ADOC
    Metanorma::Iso::Presentation::XMLConvert.new({})
      .convert("test", Asciidoctor.convert(adoc, backend: :iso, header_footer: true), true)
  end

  def convert_cells
    Dir.mktmpdir do |dir|
      path = File.join(dir, "output.docx")
      build_adapter.convert(presxml, path)
      extract_docx(path) do |doc, ns|
        [doc.xpath("//w:tc//w:t", ns).map(&:text),
         doc.xpath("//m:oMath", "m" => "http://schemas.openxmlformats.org/officeDocument/2006/math").size]
      end
    end
  end

  it "renders each number-only stem as one text run, formatted as presented" do
    texts, omaths = convert_cells

    expect(texts.size).to eq(2)
    expect(texts.first).to eq("0")
    expect(texts.last).to match(/\A101[ \u00a0\u202f\u2009]325\z/)
    expect(omaths).to eq(0)
  end
end
