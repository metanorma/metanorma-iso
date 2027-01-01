# frozen_string_literal: true

require "spec_helper"
require "metanorma"
require "ceradoc"
require "tmpdir"

RSpec.describe Metanorma::Iso::Document::Builder do
  EMBEDDED = <<~ADOC.freeze
    = Embedded document
    :docnumber: 54321
    :title-main-en: Embedded document title
    :language: en
    :doctype: international-standard
    :docstage: 60
    :docsubstage: 60
    :mn-document-class: iso

    == Scope

    Adopted body scope.
  ADOC

  WRAPPER_HEADER = <<~ADOC.freeze
    = Wrapper document
    :docnumber: 12345
    :title-main-en: Wrapper document title
    :language: en
    :doctype: international-standard
    :docstage: 60
    :docsubstage: 60
    :mn-document-class: iso
  ADOC

  def build_file(path)
    document = Metanorma::Document::Builder::Source.parse(
      File.read(path), format: :asciidoc, base_dir: File.dirname(path),
      resolve_includes: true, docfile: path,
    )
    node = Metanorma::Document::Builder::Attributes.from_document(
      document, filename: path, backend: :iso,
    )
    converter = Metanorma::Document::Builder::FlavorConverter.for(:iso, node)
    Metanorma::Document::Builder.build(
      document, root_class: Metanorma::Iso::Document::Root,
                converter: converter, node: node,
    )
  end

  def text_of(model)
    Metanorma::Document::PlainText.call(model)
  end

  def derived_from(root)
    Array(root.bibdata.relation).find { |r| r.type == "derivedFrom" }
  end

  it "adopts an embedded document after the section carrying embed::" do
    Dir.mktmpdir("iso-embed") do |dir|
      File.write(File.join(dir, "embedded.adoc"), EMBEDDED)
      wrapper = File.join(dir, "wrapper.adoc")
      File.write(wrapper, <<~ADOC)
        #{WRAPPER_HEADER}
        == National foreword

        Wrapper foreword.

        embed::embedded.adoc[]
      ADOC

      root = build_file(wrapper)

      sections = Array(root.sections.clause)
      expect(sections.map { |s| text_of(s.title) }.first(2))
        .to eq(["National foreword", "Scope"])
      expect(sections.last.type).to eq("scope")
      expect(text_of(sections.last)).to include("Adopted body scope.")
      expect(root.to_xml).not_to include("<embed")

      relation = derived_from(root)
      expect(relation).not_to be_nil
      expect(relation.bibitem.title.first.content)
        .to include("Embedded document title")
    end
  end

  it "adopts a top-level embedded document into the document body" do
    Dir.mktmpdir("iso-embed") do |dir|
      File.write(File.join(dir, "embedded.adoc"), EMBEDDED)
      wrapper = File.join(dir, "wrapper.adoc")
      File.write(wrapper, <<~ADOC)
        #{WRAPPER_HEADER}
        embed::embedded.adoc[]
      ADOC

      root = build_file(wrapper)

      sections = Array(root.sections.clause)
      expect(sections.map { |s| text_of(s.title) }).to eq(["Scope"])
      expect(text_of(sections.first)).to include("Adopted body scope.")
      expect(root.to_xml).not_to include("<embed")
      expect(derived_from(root)).not_to be_nil
    end
  end
end
