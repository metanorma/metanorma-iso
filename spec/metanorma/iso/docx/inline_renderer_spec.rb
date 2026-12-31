# frozen_string_literal: true

require_relative "spec_helper"

RSpec.describe Metanorma::Iso::Docx::InlineRenderer do
  let(:mapping) { Metanorma::Iso::Docx::StyleMapping.new }
  let(:context) { Metanorma::Iso::Docx::Context.new }
  let(:doc) { Uniword::Builder::DocumentBuilder.new }
  let(:resolver) { Metanorma::Iso::Docx::StyleResolver.new(mapping, context) }
  let(:renderer) { described_class.new(context, resolver, doc) }

  def build_para
    Uniword::Builder::ParagraphBuilder.new
  end

  def extract_text_from_para(para)
    built = para.build
    return "" unless built

    built.runs.map { |r| run_text(r) }.join
  end

  describe "#render (text-only paragraph)" do
    it "renders plain text content" do
      xml = minimal_iso_xml(<<~INNER)
        <preface>
          <foreword id="fw">
            <fmt-title>Foreword</fmt-title>
            <p>Hello world</p>
          </foreword>
        </preface>
      INNER
      root = parse_iso_document(xml)
      para_node = root.preface.foreword.first.paragraphs.first

      para = build_para
      renderer.render(para_node, para)
      text = extract_text_from_para(para)
      expect(text).to eq("Hello world")
    end
  end

  describe "inline formatting" do
    it "renders italic text" do
      xml = minimal_iso_xml(<<~INNER)
        <preface>
          <foreword id="fw">
            <fmt-title>Foreword</fmt-title>
            <p><em>italic text</em></p>
          </foreword>
        </preface>
      INNER
      root = parse_iso_document(xml)
      para_node = root.preface.foreword.first.paragraphs.first

      para = build_para
      renderer.render(para_node, para)
      # Verify it renders without error (bold/italic flags on runs)
      expect { renderer.render(para_node, para) }.not_to raise_error
    end

    it "renders bold text" do
      xml = minimal_iso_xml(<<~INNER)
        <preface>
          <foreword id="fw">
            <fmt-title>Foreword</fmt-title>
            <p><strong>bold text</strong></p>
          </foreword>
        </preface>
      INNER
      root = parse_iso_document(xml)
      para_node = root.preface.foreword.first.paragraphs.first

      para = build_para
      expect { renderer.render(para_node, para) }.not_to raise_error
    end

    it "renders subscript text" do
      xml = minimal_iso_xml(<<~INNER)
        <preface>
          <foreword id="fw">
            <fmt-title>Foreword</fmt-title>
            <p>H<sub>2</sub>O</p>
          </foreword>
        </preface>
      INNER
      root = parse_iso_document(xml)
      para_node = root.preface.foreword.first.paragraphs.first

      para = build_para
      expect { renderer.render(para_node, para) }.not_to raise_error
    end

    it "renders superscript text" do
      xml = minimal_iso_xml(<<~INNER)
        <preface>
          <foreword id="fw">
            <fmt-title>Foreword</fmt-title>
            <p>x<sup>2</sup></p>
          </foreword>
        </preface>
      INNER
      root = parse_iso_document(xml)
      para_node = root.preface.foreword.first.paragraphs.first

      para = build_para
      expect { renderer.render(para_node, para) }.not_to raise_error
    end

    it "renders mixed inline content preserving order" do
      xml = minimal_iso_xml(<<~INNER)
        <preface>
          <foreword id="fw">
            <fmt-title>Foreword</fmt-title>
            <p>Hello <em>beautiful</em> world</p>
          </foreword>
        </preface>
      INNER
      root = parse_iso_document(xml)
      para_node = root.preface.foreword.first.paragraphs.first

      para = build_para
      renderer.render(para_node, para)
      text = extract_text_from_para(para)
      expect(text).to eq("Hello beautiful world")
    end
  end

  describe "formatted mixed content" do
    %w[strong em].each do |tag|
      it "preserves links, math and text order inside #{tag}", :aggregate_failures do # rubocop:disable RSpec/ExampleLength
        node = Metanorma::Document::Components::Paragraphs::ParagraphBlock.from_xml(
          "<p><#{tag}>before <xref target=\"c1\">clause</xref> between " \
          '<stem type="MathML"><math xmlns="http://www.w3.org/1998/Math/MathML"><mi>x</mi></math><asciimath>x</asciimath></stem> ' \
          "then <link target=\"https://example.org\">web</link> after</#{tag}></p>",
        )
        para = build_para
        renderer.render(node, para)
        xml = Nokogiri::XML(para.model.to_xml)
        expect(xml.xpath("//*[local-name()='t']").map(&:text))
          .to eq(["before ", "clause", " between ", "x", " then ", "web", " after"])
        expect(xml.xpath("//*[local-name()='hyperlink']").size).to eq(2)
        expect(xml.xpath("//*[local-name()='oMath']").size).to eq(1)
        property = tag == "strong" ? "b" : "i"
        expect(xml.xpath("//*[local-name()='hyperlink']//*[local-name()='rPr']/*[local-name()='#{property}']").size).to eq(2)
      end
    end
  end

  describe "InlineCode character styles" do
    it "renders <tt> as a run with InlineCode rStyle" do
      xml = minimal_iso_xml(<<~INNER)
        <preface>
          <foreword id="fw">
            <fmt-title>Foreword</fmt-title>
            <p>Use <tt>console.log()</tt> here.</p>
          </foreword>
        </preface>
      INNER
      root = parse_iso_document(xml)
      para_node = root.preface.foreword.first.paragraphs.first

      para = build_para
      renderer.render(para_node, para)
      built = para.build

      code_run = built.runs.find { |r| run_text(r).include?("console.log") }
      expect(code_run).not_to be_nil
      style_value = para_style_value(code_run)
      expect(style_value).to eq("InlineCode"),
        "<tt> should carry InlineCode rStyle, got: #{style_value.inspect}"
    end
  end

  describe "#render_inline_element" do
    it "renders a br element as newline" do
      xml = minimal_iso_xml(<<~INNER)
        <preface>
          <foreword id="fw">
            <fmt-title>Foreword</fmt-title>
            <p>Line 1<br/>Line 2</p>
          </foreword>
        </preface>
      INNER
      root = parse_iso_document(xml)
      para_node = root.preface.foreword.first.paragraphs.first

      para = build_para
      renderer.render(para_node, para)
      expect { renderer.render(para_node, para) }.not_to raise_error
    end
  end

  describe "unordered list rendering" do
    it "renders a simple unordered list" do
      xml = minimal_iso_xml(<<~INNER)
        <preface>
          <foreword id="fw">
            <fmt-title>Foreword</fmt-title>
            <ul>
              <li><p>Item 1</p></li>
              <li><p>Item 2</p></li>
            </ul>
          </foreword>
        </preface>
      INNER
      root = parse_iso_document(xml)
      list = root.preface.foreword.first.unordered_lists.first

      expect(list).not_to be_nil
      items = list.listitem
      expect(items.length).to eq(2)
    end
  end

  describe "ordered list rendering" do
    it "renders a simple ordered list" do
      xml = minimal_iso_xml(<<~INNER)
        <preface>
          <foreword id="fw">
            <fmt-title>Foreword</fmt-title>
            <ol type="arabic">
              <li><p>First</p></li>
              <li><p>Second</p></li>
            </ol>
          </foreword>
        </preface>
      INNER
      root = parse_iso_document(xml)
      list = root.preface.foreword.first.ordered_lists.first

      expect(list).not_to be_nil
      items = list.listitem
      expect(items.length).to eq(2)
    end
  end

  describe "cross-reference rendering" do
    it "renders a link with href as an external hyperlink" do
      xml = minimal_iso_xml(<<~INNER)
        <preface>
          <foreword id="fw">
            <fmt-title>Foreword</fmt-title>
            <p>Visit <link target="https://example.com">example</link> site</p>
          </foreword>
        </preface>
      INNER
      root = parse_iso_document(xml)
      para_node = root.preface.foreword.first.paragraphs.first

      para = build_para
      expect { renderer.render(para_node, para) }.not_to raise_error
    end

    it "renders an xref as an internal hyperlink" do
      xml = minimal_iso_xml(<<~INNER)
        <preface>
          <foreword id="fw">
            <fmt-title>Foreword</fmt-title>
            <p>See <xref target="section1">Section 1</xref> for details</p>
          </foreword>
        </preface>
      INNER
      root = parse_iso_document(xml)
      para_node = root.preface.foreword.first.paragraphs.first

      para = build_para
      expect { renderer.render(para_node, para) }.not_to raise_error
    end
  end

  describe "bookmark rendering" do
    it "renders a bookmark element" do
      xml = minimal_iso_xml(<<~INNER)
        <preface>
          <foreword id="fw">
            <fmt-title>Foreword</fmt-title>
            <p>Text with <bookmark id="bm1"/> marker</p>
          </foreword>
        </preface>
      INNER
      root = parse_iso_document(xml)
      para_node = root.preface.foreword.first.paragraphs.first

      para = build_para
      expect { renderer.render(para_node, para) }.not_to raise_error
    end
  end

  describe "mixed inline content" do
    it "renders bold and italic in sequence" do
      xml = minimal_iso_xml(<<~INNER)
        <preface>
          <foreword id="fw">
            <fmt-title>Foreword</fmt-title>
            <p>Normal <strong>bold</strong> <em>italic</em> normal</p>
          </foreword>
        </preface>
      INNER
      root = parse_iso_document(xml)
      para_node = root.preface.foreword.first.paragraphs.first

      para = build_para
      renderer.render(para_node, para)
      text = extract_text_from_para(para)
      expect(text).to eq("Normal bold italic normal")
    end

    it "renders sub and sup in the same paragraph" do
      xml = minimal_iso_xml(<<~INNER)
        <preface>
          <foreword id="fw">
            <fmt-title>Foreword</fmt-title>
            <p>H<sub>2</sub>O at x<sup>2</sup> speed</p>
          </foreword>
        </preface>
      INNER
      root = parse_iso_document(xml)
      para_node = root.preface.foreword.first.paragraphs.first

      para = build_para
      renderer.render(para_node, para)
      text = extract_text_from_para(para)
      expect(text).to eq("H2O at x2 speed")
    end

    it "renders xref and link preserving text" do
      xml = minimal_iso_xml(<<~INNER)
        <preface>
          <foreword id="fw">
            <fmt-title>Foreword</fmt-title>
            <p>See <xref target="s1">Section 1</xref> and <link target="https://example.com">website</link> end</p>
          </foreword>
        </preface>
      INNER
      root = parse_iso_document(xml)
      para_node = root.preface.foreword.first.paragraphs.first

      para = build_para
      expect { renderer.render(para_node, para) }.not_to raise_error
    end
  end

  describe "empty and edge cases" do
    it "renders a paragraph with only whitespace text" do
      xml = minimal_iso_xml(<<~INNER)
        <preface>
          <foreword id="fw">
            <fmt-title>Foreword</fmt-title>
            <p>   </p>
          </foreword>
        </preface>
      INNER
      root = parse_iso_document(xml)
      para_node = root.preface.foreword.first.paragraphs.first

      para = build_para
      expect { renderer.render(para_node, para) }.not_to raise_error
    end
  end

  describe "SpanElement rendering" do
    it "renders spans as plain text without character styles" do
      xml = minimal_iso_xml(<<~INNER)
        <bibliography>
          <references id="bib" normative="true">
            <bibitem id="ISO712" anchor="ISO712">
              <biblio-tag><span class="stdpublisher">ISO </span><span class="stddocNumber">712</span></biblio-tag>
            </bibitem>
          </references>
        </bibliography>
      INNER
      root = parse_iso_document(xml)
      bibitem = root.bibliography.references.first.references.first
      tag = bibitem.biblio_tag

      para = build_para
      expect { renderer.render(tag, para) }.not_to raise_error
      text = extract_text_from_para(para)
      expect(text).to include("ISO")
      expect(text).to include("712")
    end
  end

  describe "preserve_whitespace mode" do
    it "converts newlines to line breaks" do
      para = build_para
      renderer.preserve_whitespace = true
      renderer.send(:add_text, para, "line1\nline2\nline3")

      built = para.build
      runs = built.runs

      # Should have: "line1" + br + "line2" + br + "line3"
      text_runs = runs.select { |r| !run_text(r).empty? }
      br_runs = runs.select { |r| Array(r.break).any? }

      expect(text_runs.map { |r| run_text(r) }).to eq(["line1", "line2", "line3"])
      expect(br_runs.length).to eq(2)

      renderer.preserve_whitespace = false
    end

    it "handles leading and trailing newlines" do
      para = build_para
      renderer.preserve_whitespace = true
      renderer.send(:add_text, para, "\nfirst\n")

      built = para.build
      runs = built.runs
      br_runs = runs.select { |r| r.break }

      expect(br_runs.length).to be >= 1

      renderer.preserve_whitespace = false
    end

    it "handles empty string gracefully" do
      para = build_para
      renderer.preserve_whitespace = true
      expect { renderer.send(:add_text, para, "") }.not_to raise_error

      renderer.preserve_whitespace = false
    end

    it "handles single line without newlines" do
      para = build_para
      renderer.preserve_whitespace = true
      renderer.send(:add_text, para, "single line")

      built = para.build
      text_runs = built.runs.select { |r| !run_text(r).empty? }
      br_runs = built.runs.select { |r| Array(r.break).any? }

      expect(text_runs.map { |r| run_text(r) }).to eq(["single line"])
      expect(br_runs.length).to eq(0)

      renderer.preserve_whitespace = false
    end
  end

  describe "inline stem rendering (isodoc#898)" do
    # Presentation XML pairs each semantic <stem> with a
    # <fmt-stem><semx source="..."> twin carrying the rendered math.
    def semantic_stem(id = "s1")
      '<stem block="false" type="MathML" id="' + id + '">' \
        '<math xmlns="http://www.w3.org/1998/Math/MathML">' \
        '<mi>F</mi></math><asciimath>F</asciimath></stem>'
    end

    def fmt_stem_twin(id = "s1")
      '<fmt-stem type="MathML"><semx element="stem" source="' + id + '">' \
        '<math xmlns="http://www.w3.org/1998/Math/MathML">' \
        '<mi>F</mi></math><asciimath>F</asciimath></semx></fmt-stem>'
    end

    def paragraph_xml(content)
      minimal_iso_xml(<<~INNER)
        <preface>
          <foreword id="fw">
            <fmt-title>Foreword</fmt-title>
            <p>#{content}</p>
          </foreword>
        </preface>
      INNER
    end

    def render_paragraph(content)
      root = parse_iso_document(paragraph_xml(content))
      para_node = root.preface.foreword.first.paragraphs.first
      para = build_para
      renderer.render(para_node, para)
      para.build
    end

    it "renders a semantic stem plus fmt-stem twin as exactly one equation" do
      built = render_paragraph(
        "Symbols: #{semantic_stem}#{fmt_stem_twin} end.",
      )

      expect(built.o_maths.length).to eq(1)
      # Neither the AsciiMath source nor the semantic twin's text may
      # leak as runs beside the equation.
      expect(built.text).to eq("Symbols:  end.")
    end

    it "renders a semantic stem without a twin as one equation" do
      built = render_paragraph("Value #{semantic_stem} shown.")

      expect(built.o_maths.length).to eq(1)
      expect(built.text).to eq("Value  shown.")
    end

    it "renders an fmt-stem without a semantic twin as one equation" do
      built = render_paragraph("Value #{fmt_stem_twin} shown.")

      expect(built.o_maths.length).to eq(1)
      expect(built.text).to eq("Value  shown.")
    end

    it "renders an AsciiMath-only stem pair once as text" do
      semantic = '<stem block="false" type="AsciiMath" id="s2">' \
                 '<asciimath>K_L</asciimath></stem>'
      twin = '<fmt-stem type="AsciiMath"><semx element="stem" source="s2">' \
             '<asciimath>K_L</asciimath></semx></fmt-stem>'
      built = render_paragraph("Symbols: #{semantic}#{twin} end.")

      expect(built.o_maths).to be_empty
      # Exactly one textual rendering of the symbol — not K_LK_L.
      expect(built.text).to eq("Symbols: K_L end.")
    end

    it "renders a dt term stem plus twin exactly once" do
      xml = "<dt>#{semantic_stem}#{fmt_stem_twin}</dt>"
      dt_node = Metanorma::Document::Components::Lists::DtElement.from_xml(xml)

      para = build_para
      renderer.render(dt_node, para)

      expect(para.build.o_maths.length).to eq(1)
    end
  end
end
