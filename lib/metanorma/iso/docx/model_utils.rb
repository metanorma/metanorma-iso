# frozen_string_literal: true

require "base64"
require "tempfile"

module Metanorma
  module Iso
    module Docx
      # Shared utilities for model object introspection.
      #
      # Included by both Adapter and InlineRenderer to avoid duplication
      # of attribute access, text extraction, dimension parsing, and
      # ordered-content traversal.
      module ModelUtils
        # Digit groups may be split by a space, no-break space or narrow
        # no-break space ("101 325", "−9,806 65").
        NUMBER_PATTERN = /\A[+\-−]?(?:\d{1,3}(?:[   ]\d{3})+|\d+)
                          (?:[.,]\d+(?:[   ]\d+)*)?(?:[eE][+-]?\d+)?\z/x
        # Attributes carrying the rendered label ("NOTE 1", "EXAMPLE") and
        # its cross-reference label: they are never block children.
        LABEL_ATTRS = %i[name fmt_name fmt_xref_label].freeze
        # Inline vocabulary content a block may carry directly (a table
        # cell example, for one) — rendered as inline content, not walked
        # as block children.
        INLINE_ATTRS =
          Metanorma::Document::Components::Inline::Vocabulary::VocabularyXmlMapping::INLINE_MAPPINGS.values.freeze
        # Body block attributes a note-shaped block declares; the fallback
        # when the parse recorded no element order.
        BODY_ATTRS = %i[
          content p ul ol dl formula quote sourcecode admonition semx
          table figure example termexample
        ].freeze

        # Parse +xml+ into +model_class+. The mixed-content metadata the
        # conversion pipeline depends on (element_order for ordered walking,
        # map_all_content for raw text). The leptris adapter populates both
        # and carries the Relaton bibliographic record nested in the
        # document; the parse is scoped to it so a process-wide adapter
        # switch (math conversion, another gem) cannot change the engine.
        def parse_model_with_ordering(model_class, xml)
          if defined?(Lutaml::Model::AdapterScope)
            Lutaml::Model::AdapterScope.with(xml: :leptris) do
              model_class.from_xml(xml)
            end
          else
            model_class.from_xml(xml)
          end
        end

        # Whether a model node carries element_order information
        # (i.e., uses lutaml-model's ordered mapping mode).
        def ordered?(node)
          node.is_a?(Lutaml::Model::Serializable) &&
            node.element_order.is_a?(Array) &&
            !node.element_order.empty?
        end

        # The block-level element children of +node+ in document order:
        # the ordered children that are neither label attributes nor inline
        # content, with presentation semx wrappers unwrapped. A block
        # parsed without an element order falls back to its declared body
        # attributes.
        def block_children(node)
          children = if ordered?(node)
                       ordered_block_children(node)
                     else
                       BODY_ATTRS.flat_map { |attr| Array(attribute_value(node, attr)) }
                     end
          children.flat_map do |child|
            if child.is_a?(Metanorma::Document::Components::Inline::SemxElement)
              block_children(child)
            else
              child
            end
          end
        end

        # The ordered block children of +node+: element_order elements
        # mapped to block (not label, not inline) attributes. A semx
        # wrapper passes through so #block_children can unwrap the blocks
        # it carries (a presentation definition or note wraps its body).
        def ordered_block_children(node)
          mapping = build_element_mapping(node) || {}
          indices = Hash.new(0)
          node.element_order.filter_map do |el|
            next unless el.element?

            attr = mapping[el.name]
            next unless attr
            next if LABEL_ATTRS.include?(attr.to_sym)
            next if INLINE_ATTRS.include?(attr.to_sym) && attr.to_sym != :semx

            coll = node.public_send(attr)
            if coll.is_a?(Array)
              idx = indices[attr]
              indices[attr] += 1
              coll[idx]
            else
              coll
            end
          end
        end

        # The block carries inline content directly: text runs or inline
        # vocabulary children.
        def inline_content?(node)
          return false unless node.class.attributes.key?(:text)

          text = Array(node.text).any? { |run| !run.to_s.strip.empty? }
          return true if text

          ordered?(node) && node.element_order.any? do |el|
            next false unless el.element?

            attr = build_element_mapping(node)&.[](el.name)
            attr && INLINE_ATTRS.include?(attr.to_sym)
          end
        end

        # Collect all text from a model node into a single string.
        def collect_text(node)
          return node.to_s if node.is_a?(String)
          return "" unless node

          extract_texts(node).compact.join
        end

        # Collect all text from a model node, walking element_order when
        # available so that mixed-content elements (titles, formattedref,
        # etc.) yield their full text content in document order. Falls
        # back to collect_text when element_order is not present.
        def collect_all_text(node)
          return node.to_s if node.is_a?(String)
          return "" unless node
          return collect_text(node) unless ordered?(node)

          segments = []
          each_ordered_element(node) do |type, obj|
            case type
            when :text then segments << obj.to_s
            when :element then segments << collect_all_text(obj)
            end
          end
          segments.join
        end

        # Extract text arrays from a model node's :text, :content, and
        # :content_text attributes.
        def extract_texts(node)
          return [] unless node.is_a?(Lutaml::Model::Serializable)

          texts = []
          [:text, :content, :content_text].each do |attr|
            next unless node.class.attributes.key?(attr)

            val = node.public_send(attr)
            case val
            when Array then texts.concat(val.grep(String))
            when String then texts << val
            end
          end
          texts.compact.reject { |t| mathml_content?(t) }
        end

        # Read a single attribute from +node+ if the attribute is
        # declared on its class. Returns nil otherwise. Avoids
        # NoMethodError when callers walk heterogeneous model trees.
        # Parsing a bibitem yields the plain Relaton::Bib::ItemData object
        # the wrapper classes model (a ReferenceItemData), which carries
        # its values as accessors rather than Lutaml attributes.
        def attribute_value(node, attr)
          if node.is_a?(Lutaml::Model::Serializable)
            return nil unless node.class.attributes.key?(attr)

            node.public_send(attr)
          elsif node.is_a?(::Relaton::Bib::ItemData) &&
              node.respond_to?(attr)
            node.public_send(attr)
          end
        end

        # Read a collection-valued attribute from +node+. Always returns
        # an Array (empty when the attribute is missing or nil).
        def attribute_collection(node, attr)
          value = attribute_value(node, attr)
          Array(value)
        end

        def mathml_content?(text)
          text.include?("<mstyle") || text.include?("<m:math") ||
            text.include?("<math ") || text.include?("<math>")
        end

        # Build the element-name → attribute-name mapping from a node's
        # XML mapping definition. Results are cached per model class.
        # Returns nil if the node has no ordered content or no mapping.
        ELEMENT_MAPPING_CACHE = {}

        def build_element_mapping(node)
          return nil unless ordered?(node)

          klass = node.class
          cached = ELEMENT_MAPPING_CACHE[klass]
          return cached if cached

          xml_mapping = klass.mappings_for(:xml, node.lutaml_register)
          return nil unless xml_mapping

          mapping = {}
          xml_mapping.mapping_elements_hash.each_value do |rule_or_array|
            Array(rule_or_array).each do |rule|
              mapping[rule.name] = rule.to
              mapping[rule.name.to_s] = rule.to if rule.name.is_a?(Symbol)
            end
          end
          ELEMENT_MAPPING_CACHE[klass] = mapping
          mapping
        end

        # Iterate a node's element_order in document order, yielding
        # [:text, String] for text nodes and [:element, Object] for
        # mapped model objects.
        def each_ordered_element(node, allow_filter: nil)
          return enum_for(__method__, node, allow_filter: allow_filter) unless block_given?
          return unless ordered?(node)

          element_to_attr = build_element_mapping(node)
          return unless element_to_attr

          indices = Hash.new(0)
          node.element_order.each do |el|
            if el.text?
              text = el.text_content
              yield(:text, text) if text
            elsif el.element?
              attr_name = element_to_attr[el.name]
              next unless attr_name
              next if allow_filter && !allow_filter.include?(attr_name)

              coll = node.public_send(attr_name)
              obj = if coll.is_a?(Array)
                      idx = indices[attr_name]
                      indices[attr_name] += 1
                      coll[idx]
                    else
                      coll
                    end
              yield(:element, obj) if obj
            end
          end
        end

        # Convert a data:image/...;base64,... URI to a Tempfile path.
        def extract_data_uri_to_tempfile(data_uri)
          match = data_uri.match(%r{^data:image/(\w+);base64,(.+)$}m)
          unless match
            raise ArgumentError, "Unsupported data URI format"
          end

          ext = match[1] == "jpeg" ? "jpg" : match[1]
          data = Base64.decode64(match[2])

          tmp = Tempfile.new(["img", ".#{ext}"])
          tmp.binmode
          tmp.write(data)
          tmp.close
          # Ruby deletes the file once nothing refers to the Tempfile
          (@image_tempfiles ||= []) << tmp
          tmp.path
        end

        # Convert a CSS-style dimension string to EMU (for images) or
        # twips (for tables, depending on suffix).
        def parse_dimension(value)
          return nil unless value
          return nil if value == "auto"

          if value.end_with?("pt")
            (value.to_f * 20).to_i
          elsif value.end_with?("px")
            (value.to_f * 9525).to_i
          elsif value.end_with?("cm")
            (value.to_f * 360_000).to_i
          elsif value.end_with?("in")
            (value.to_f * 914_400).to_i
          else
            value.to_i
          end
        end

        # Parse a width value that may be a bare integer (twips) or a
        # CSS dimension string.
        def parse_twips(value)
          return nil unless value
          return value.to_i if value.match?(/\A\d+\z/)

          parse_dimension(value)
        end
      end
    end
  end
end
