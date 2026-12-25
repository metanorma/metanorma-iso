# frozen_string_literal: true

require "metanorma/iso/converter"

module Metanorma
  module Iso
    # Ceradoc front-end support for the ISO flavor: builds the ISO bibdata
    # from AsciiDoc document attributes through the shared Ceradoc bridge
    # and the flavor converter's metadata front end.
    module Ceradoc
      def self.bibdata(attributes)
        node = Metanorma::Ceradoc::AttributeNode.new(attributes)
        converter = Metanorma::Ceradoc::SemanticConverter.for(:iso, node)
        Metanorma::Ceradoc::Bibdata.build(node, converter)
      end

      def self.bibdata_xml(attributes)
        bibdata(attributes).to_xml
      end
    end
  end
end
