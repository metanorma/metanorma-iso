# frozen_string_literal: true

require_relative "spec_helper"

# The presentation XML writes each stem twice — the semantic <stem> and
# its <fmt-stem> twin — and carries root metadata for other outputs. The
# adapter reads both from the document model: the twin pair renders once,
# and the root metadata renders nothing.
RSpec.describe "DOCX stem twins and root metadata" do
  MATHML = "http://www.w3.org/1998/Math/MathML"
  MATH = "<math xmlns=\"#{MATHML}\"><mi>x</mi><mo>+</mo><mn>1</mn></math>".freeze

  def body_texts_and_math(sections, root_extras: "")
    xml = minimal_iso_xml("#{root_extras}<sections>#{sections}</sections>")
    Dir.mktmpdir do |dir|
      path = File.join(dir, "output.docx")
      build_adapter.convert(xml, path)
      extract_docx(path) do |doc, ns|
        [doc.xpath("//w:body//w:t", ns).map(&:text),
         doc.xpath("//m:oMath", "m" => "http://schemas.openxmlformats.org/officeDocument/2006/math").size]
      end
    end
  end

  describe "a semantic stem beside its fmt-stem twin" do
    let(:sections) do
      <<~XML
        <clause id="c"><title>Scope</title>
          <p id="p">Value <stem id="s1" type="MathML">#{MATH}<asciimath>x+1</asciimath></stem>
          <fmt-stem type="MathML"><semx element="stem" source="s1">#{MATH}<asciimath>x+1</asciimath></semx></fmt-stem> end</p>
        </clause>
      XML
    end

    it "renders the equation once" do
      _, omaths = body_texts_and_math(sections)

      expect(omaths).to eq(1)
    end
  end

  describe "root metadata written for other outputs" do
    let(:extras) do
      "<metanorma-extension><presentation-metadata><cover-logo>LOGO</cover-logo>" \
        "</presentation-metadata></metanorma-extension>" \
        "<localized-strings><localized-string key='k'>LABELTEXT</localized-string></localized-strings>" \
        "<fmt-footnote-container/><termdocsource/>"
    end
    let(:sections) { '<clause id="c"><title>Scope</title><p>Body text.</p></clause>' }

    it "renders none of it" do
      with_extras, _ = body_texts_and_math(sections, root_extras: extras)
      plain, _ = body_texts_and_math(sections)

      expect(with_extras).to eq(plain)
      expect(with_extras.join).not_to include("LABELTEXT", "LOGO")
    end
  end
end
