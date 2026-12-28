# frozen_string_literal: true

module Metanorma
  module Iso::Document
    module Blocks
      # The new content of an amend in presentation form: the
      # <quote type="newcontent"> inside <semx element="amend">. Its blocks
      # carry the labels isodoc computed (fmt-name "NOTE 2", "Figure A.1 —",
      # an added annex flattened to an "Annex E (normative)" floating title),
      # which the semantic <amend><newcontent> lacks.
      class AmendNewContent < Lutaml::Model::Serializable
        include Metanorma::Standoc::Document::BlockAttributes

        attribute :id, :string
        attribute :type, :string

        xml do
          element "quote"
          ordered
          map_attribute "id", to: :id
          map_attribute "type", to: :type
          Metanorma::Standoc::Document::BlockXmlMapping
            .apply_block_mappings(self)
        end
      end

      # <semx element="amend" source="..."> as isodoc writes it next to the
      # semantic <amend>: the description blocks, then the new content as
      # a <quote type="newcontent">, in document order.
      class AmendPresentation < Lutaml::Model::Serializable
        include Metanorma::Standoc::Document::BlockAttributes

        attribute :element, :string
        attribute :source, :string
        attribute :new_content, AmendNewContent, collection: true

        xml do
          element "semx"
          ordered
          map_attribute "element", to: :element
          map_attribute "source", to: :source
          Metanorma::Standoc::Document::BlockXmlMapping::BLOCK_MAPPINGS
            .each do |name, attr|
              map_element name, to: attr unless name == "quote"
            end
          map_element "quote", to: :new_content
        end

        def amend?
          element == "amend"
        end
      end
    end
  end
end
