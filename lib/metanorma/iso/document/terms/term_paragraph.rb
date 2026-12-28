# frozen_string_literal: true

module Metanorma
  module Iso::Document
    module Terms
      # A paragraph of a term entry in its source form. The term macros
      # (alt:[], deprecated:[], domain:[]) land in the paragraph that holds
      # them as the designation they name; the term cleanup lifts those
      # designations to the term entry and drops the paragraph.
      class TermParagraph < Metanorma::Document::Components::Paragraphs::ParagraphBlock
        attribute :preferred, TermDesignation, collection: true
        attribute :admitted, TermDesignation, collection: true
        attribute :deprecates, TermDesignation, collection: true
        attribute :domain, TermDomainElement

        xml do
          map_element "preferred", to: :preferred
          map_element "admitted", to: :admitted
          map_element "deprecates", to: :deprecates
          map_element "domain", to: :domain
        end
      end
    end
  end
end
