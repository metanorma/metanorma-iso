# frozen_string_literal: true

require "nokogiri"

module Metanorma
  module Iso
    # Ceradoc front-end support for the ISO flavor: builds the ISO bibdata
    # model from AsciiDoc document attributes without going through the
    # Asciidoctor body converter. The converter's metadata front end reads an
    # attribute surface, so an attribute-only node is enough to reproduce the
    # legacy bibdata exactly.
    module Ceradoc
      class AttributeNode
        attr_reader :attributes

        def initialize(attributes)
          @attributes = attributes
        end

        def attr(name, default = nil)
          key = name.to_s
          @attributes.key?(key) ? @attributes[key] : default
        end

        def attr?(name)
          @attributes.key?(name.to_s)
        end

        def set_attr(name, value)
          @attributes[name.to_s] = value
        end

        def options
          { log: Metanorma::Utils::Log.new }
        end

        def document?
          true
        end

        def blocks?
          false
        end

        def attr_named(name)
          attr(name)
        end
      end

      def self.bibdata(attributes)
        node = AttributeNode.new(attributes)
        converter = Metanorma::Iso::Converter.new(:iso, {})
        converter.init(node)
        builder = Nokogiri::XML::Builder.new
        converter.front(node, builder)
        builder.doc.root
      end

      def self.bibdata_xml(attributes)
        bibdata(attributes).to_xml
      end
    end
  end
end
