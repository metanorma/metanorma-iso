# frozen_string_literal: true

require_relative "spec_helper"

LIST_ANNOTATION = <<~XML
  <annotation date="2026-01-01" reviewer="ISO" id="a1">
    <ul id="u1">
      <li id="l1"><fmt-name>—</fmt-name><p>Give the title.</p></li>
      <li id="l2"><fmt-name>—</fmt-name><p>State the scope.</p></li>
    </ul>
  </annotation>
XML

INLINE_ANNOTATION = <<~XML
  <annotation date="2026-01-01" reviewer="ISO" id="a1">
    <p>See <em>Clause 12</em> of the Directives.</p>
  </annotation>
XML

MIXED_ANNOTATION = <<~XML
  <annotation date="2026-01-01" reviewer="ISO" id="a1">
    <ol><li><fmt-name>1)</fmt-name><p>First.</p></li></ol>
    <p>Middle.</p>
    <ul><li><fmt-name>—</fmt-name><p>Last.</p></li></ul>
  </annotation>
XML

LIST_ROOT = <<~XML
  <metanorma xmlns="https://www.metanorma.org/ns/standoc">
    <annotation-container>
      <annotation id="a1"><ul><li><p>Item</p></li></ul></annotation>
    </annotation-container>
  </metanorma>
XML

RSpec.describe Metanorma::Iso::Docx::CommentRenderer do
  let(:adapter) { build_adapter }
  let(:resolver) { adapter.resolver }
  let(:context) { Metanorma::Iso::Docx::Context.new }
  let(:doc) { adapter.send(:create_document) }
  let(:inline) { Metanorma::Iso::Docx::InlineRenderer.new(context, resolver, doc) }
  let(:renderer) { described_class.new(resolver, inline) }

  # Parse an <annotation-container> fragment into the structured model the
  # renderer consumes (fmt-annotation-body elements live in the body inline
  # flow, not in the container).
  def parse_container(inner)
    Metanorma::IsoDocument::AnnotationContainer.from_xml(
      "<annotation-container xmlns=\"https://www.metanorma.org/ns/iso\">" \
      "#{inner}</annotation-container>"
    )
  end

  def list_comment
    renderer.render(parse_container(LIST_ANNOTATION), doc).comments.first
  end

  def comment_text(comment)
    comment.paragraphs.flat_map do |p|
      p.runs.flat_map { |r| Array(r.text).map(&:to_s) }
    end.join
  end

  describe "#render" do
    it "parses annotations from the annotation_container model" do
      container = parse_container(<<~XML)
        <annotation date="2026-01-01" reviewer="ISO" id="ann1" from="s1" to="s1">
          <p>Test comment.</p>
        </annotation>
      XML

      result = renderer.render(container, doc)

      expect(result).not_to be_nil
      expect(result.count).to eq(1)
      comment = result.comments.first
      expect(comment.author).to eq("ISO")
      expect(comment_text(comment)).to include("Test comment.")
    end

    it "assigns sequential comment IDs" do
      container = parse_container(<<~XML)
        <annotation date="2026-01-01" reviewer="A" id="a1"><p>First</p></annotation>
        <annotation date="2026-01-01" reviewer="B" id="a2"><p>Second</p></annotation>
      XML

      result = renderer.render(container, doc)

      expect(result.count).to eq(2)
      expect(result.comments.first.comment_id).to eq("1")
      expect(result.comments.last.comment_id).to eq("2")
    end

    it "maps annotation IDs to comment IDs" do
      container = parse_container(<<~XML)
        <annotation date="2026-01-01" reviewer="ISO" id="a1"><p>Test</p></annotation>
      XML

      renderer.render(container, doc)

      expect(renderer.comment_id_map).to include("a1" => "1")
    end

    it "handles nil annotation_container" do
      result = renderer.render(nil, doc)
      expect(result).to be_nil
    end

    it "handles a container with no annotations" do
      container = parse_container("")
      result = renderer.render(container, doc)
      expect(result).to be_nil
    end

    it "looks up comment IDs by annotation target ID" do
      container = parse_container(<<~XML)
        <annotation date="2026-01-01" reviewer="ISO" id="target-456"><p>Test</p></annotation>
      XML

      renderer.render(container, doc)

      expect(renderer.lookup_comment_id("target-456")).to eq("1")
      expect(renderer.lookup_comment_id("nonexistent")).to be_nil
    end

    it "writes one comment paragraph per list item" do
      expect(list_comment.paragraphs.size).to eq(2)
    end

    it "keeps each list item's marker and text" do
      expect(comment_text(list_comment))
        .to eq("— Give the title.— State the scope.")
    end

    it "keeps mixed paragraphs and lists in source order" do
      result = renderer.render(parse_container(MIXED_ANNOTATION), doc)
      expect(comment_text(result.comments.first))
        .to eq("1) First.Middle.— Last.")
    end

    it "keeps the text of inline markup in a paragraph" do
      result = renderer.render(parse_container(INLINE_ANNOTATION), doc)
      expect(comment_text(result.comments.first))
        .to eq("See Clause 12 of the Directives.")
    end

    it "parses a list-bodied annotation through the ISO root model" do
      root = Metanorma::Iso::Document::Root.from_xml(LIST_ROOT)
      expect(root.annotation_container.annotations.first.unordered_lists.size)
        .to eq(1)
    end

    it "leaves no comments on the adapter's next document" do
      container = parse_container(<<~XML)
        <annotation date="2026-01-01" reviewer="ISO" id="a1"><p>Test</p></annotation>
      XML
      renderer.render(container, doc)

      expect(adapter.send(:create_document).model.comments).to be_nil
    end
  end
end
