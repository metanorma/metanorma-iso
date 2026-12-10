# frozen_string_literal: true

module Metanorma
  module Iso::Document
    module Metadata
      # Abstract base class for typed title elements.
      # Subclasses correspond to different title types in ISO XML:
      # - TitleFull: type="main"
      # - TitleIntro: type="title-intro"
      # - TitleMain: type="title-main"
      # - TitlePart: type="title-part"
      # - TitlePartPrefix: type="title-part-prefix"
      #
      # A title is mixed content: text interleaved with inline elements such
      # as <sup>, <sub>, <em>, <strong>, <tt>, <fn> and <stem>. Flavors that
      # reuse this class (m3aawg puts a superscript in "M3AAWG") would lose
      # the inline text if the content were a plain string.
      class AbstractTitle < Lutaml::Model::Serializable
        attribute :_type, :string
        attribute :language, :string
        attribute :format, :string
        attribute :content, :string, collection: true
        # Plain-text reading of the title, derived from the mixed content;
        # not mapped in XML, serialised in JSON.
        attribute :value, :string
        attribute :semx_id, :string
        attribute :em,
                  Metanorma::Document::Components::Inline::EmRawElement,
                  collection: true
        attribute :strong,
                  Metanorma::Document::Components::Inline::StrongRawElement,
                  collection: true
        attribute :sub,
                  Metanorma::Document::Components::Inline::SubElement,
                  collection: true
        attribute :sup,
                  Metanorma::Document::Components::Inline::SupElement,
                  collection: true
        attribute :tt,
                  Metanorma::Document::Components::Inline::TtElement,
                  collection: true
        attribute :fn,
                  Metanorma::Document::Components::Inline::FnElement,
                  collection: true
        # Presentation-XML titles can carry inline equations (BIPM SI MEP
        # part titles embed the recommended frequency); without a receiver
        # the <stem> child parses into element_order and its content is
        # lost.
        attribute :stem,
                  "Metanorma::Document::Components::Inline::StemInlineElement",
                  collection: true

        xml do
          mixed_content
          map_attribute "language", to: :language
          map_attribute "type", to: :_type
          map_attribute "format", to: :format
          map_content to: :content
          map_attribute "semx-id", to: :semx_id
          map_element "em", to: :em
          map_element "strong", to: :strong
          map_element "sub", to: :sub
          map_element "sup", to: :sup
          map_element "tt", to: :tt
          map_element "fn", to: :fn
          map_element "stem", to: :stem
        end

        json do
          map "_type", to: :_type
          map "language", to: :language
          map "value", to: :value,
                       with: { to: :write_json_value, from: :read_json_value }
        end

        # The title as one string: text and inline element text in document
        # order, without markup (<sup>3</sup> contributes "3").
        def value
          return Array(content).join unless element_order

          text_of(self)
        end

        def value=(text)
          return if Lutaml::Model::Utils.uninitialized?(text)

          unset = !@value_initialized
          @value_initialized = true
          @value = text
          # XML seeds the unmapped value after parsing the mixed content.
          return if text.nil? && unset

          value_set_for(:value)
          self.content = text.nil? ? [] : [text.to_s]
          self.element_order = nil
          %i[em strong sub sup tt fn stem].each do |name|
            public_send("#{name}=", [])
          end
        end

        def write_json_value(model, json)
          text = model.value
          json["value"] = text unless text.empty? && Array(model.content).empty?
        end

        def read_json_value(model, text)
          model.value = text.to_s
        end

        private

        def text_of(node)
          return node if node.is_a?(String)
          return "" unless node.is_a?(Lutaml::Model::Serializable)

          # Non-mixed children (sub, fn, stem) still record XML order.
          return unmixed_text(node) unless node.mixed? || node.ordered?

          runs = node.each_mixed_content.to_a
          if runs.empty?
            return node.respond_to?(:text) ? Array(node.text).join : ""
          end

          runs.map { |run| text_of(run) }.join
        end

        def unmixed_text(node)
          mapping = node.class.mappings_for(:xml, node.lutaml_register)
          rules = mapping.mapping_elements_hash.values.flatten
          indices = Hash.new(0)
          Array(node.element_order).map do |element|
            next element.text_content if element.text?

            rule = rules.find { |candidate| candidate.name.to_s == element.name }
            next unless rule

            index = indices[rule.to]
            indices[rule.to] += 1
            text_of(Array(node.public_send(rule.to))[index])
          end.join
        end
      end
    end
  end
end
