# frozen_string_literal: true

module Metanorma
  module Iso::Document
    module Sections
      # Prefatory clauses in an ISO/IEC document.
      # Corresponds to isostandard.rng:
      #   preface = element preface { abstract?, foreword, introduction? }
      # Tastes add national and regional forewords as sibling <foreword>
      # elements, so foreword is a collection.
      #
      # Flavors using the ISO adapter can also supply acknowledgements
      # and an executive summary in their presentation XML.
      #
      # The `clause` mapping is a documented extension required by real ISO
      # presentation output, which emits front-matter clauses such as
      # `<clause type="toc">` ahead of the foreword. `content` mirrors
      # `clause` for the generic preface-content consumers (e.g. the mirror
      # renderer), matching the runtime behavior of the previous inherited
      # dual mapping.
      class IsoPreface < Lutaml::Model::Serializable
        attribute :abstract, IsoAbstractSection
        attribute :foreword, IsoForewordSection, collection: true
        attribute :introduction, IsoClauseSection
        attribute :acknowledgements, IsoClauseSection
        attribute :executivesummary, IsoClauseSection

        # Presentation front-matter clauses (e.g. table of contents placeholder)
        attribute :clause, IsoClauseSection, collection: true
        attribute :content, Metanorma::Standoc::Document::Sections::ContentSection,
                  collection: true

        # Presentation-specific attributes
        attribute :semx_id, :string
        attribute :displayorder, :integer

        xml do
          element "preface"
          ordered

          map_element "abstract",     to: :abstract
          map_element "foreword",     to: :foreword
          map_element "introduction", to: :introduction
          map_element "acknowledgements", to: :acknowledgements
          map_element "executivesummary", to: :executivesummary
          map_element "clause",       to: :clause
          map_element "clause",       to: :content

          Metanorma::Standoc::Document::SectionXmlMapping.apply_preface_attributes(self)
        end
      end
    end
  end
end
