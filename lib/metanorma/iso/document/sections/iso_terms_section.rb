# frozen_string_literal: true

module Metanorma
  module Iso::Document
    module Sections
      # Terms section specific to ISO/IEC documents.
      # Maps <terms> element with <title>, <p>, <ul>, <term> children.
      class IsoTermsSection < Lutaml::Model::Serializable
        include Metanorma::Standoc::Document::PresentationAttributes

        attribute :id, :string
        attribute :type, :string
        attribute :number, :string
        attribute :obligation, :string
        attribute :inline_header, :boolean
        attribute :unnumbered, :boolean
        attribute :toc, :string
        attribute :class_attr, :string
        attribute :title, Metanorma::Document::Components::Inline::TitleWithAnnotationElement
        attribute :p, Metanorma::Document::Components::Paragraphs::ParagraphBlock,
                  collection: true
        attribute :ul, Metanorma::Document::Components::Lists::UnorderedList,
                  collection: true
        attribute :term, Metanorma::Iso::Document::Terms::IsoTerm,
                  collection: true

        # Examples directly inside terms section
        attribute :example,
                  Metanorma::Document::Components::AncillaryBlocks::ExampleBlock,
                  collection: true

        # Notes directly inside terms section (a note before the entries,
        # e.g. on where the definitions come from)
        attribute :note,
                  Metanorma::Document::Components::Blocks::NoteBlock,
                  collection: true

        # Admonitions directly inside terms section
        attribute :admonition,
                  Metanorma::Document::Components::MultiParagraph::AdmonitionBlock,
                  collection: true

        # Definition lists directly inside terms section
        attribute :dl,
                  Metanorma::Document::Components::Lists::DefinitionList,
                  collection: true

        # Definitions section within terms
        attribute :definitions,
                  Metanorma::Standoc::Document::Sections::DefinitionSection

        # Nested terms sections (terms within terms)
        attribute :terms, IsoTermsSection, collection: true

        # Nested clause sections inside terms
        attribute :clause, IsoClauseSection, collection: true

        xml do
          element "terms"
          # Document-order walk: every sibling section model declares
          # ordered; without it lutaml-model records no element_order and
          # each_mixed_content yields nothing, so the STS term transformer
          # renders an empty term-sec.
          ordered

          Metanorma::Standoc::Document::SectionXmlMapping.apply_content_section_attributes(self)

          map_element "title", to: :title
          map_element "variant-title", to: :variant_title
          map_element "fmt-title", to: :fmt_title
          map_element "fmt-xref-label", to: :fmt_xref_label
          map_element "p", to: :p
          map_element "ul", to: :ul
          map_element "term", to: :term
          map_element "example", to: :example
          map_element "note", to: :note
          map_element "admonition", to: :admonition
          map_element "dl", to: :dl
          map_element "definitions", to: :definitions
          map_element "terms", to: :terms
          map_element "clause", to: :clause
          map_element "fmt-annotation-start", to: :fmt_annotation_start
          map_element "fmt-annotation-end", to: :fmt_annotation_end
        end
      end
    end
  end
end
