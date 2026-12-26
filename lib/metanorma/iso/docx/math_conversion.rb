# frozen_string_literal: true

require "plurimath"
require "omml"
require "mml"

module Metanorma
  module Iso
    module Docx
      # Shared math conversion for stem content.
      #
      # Used by FormulaRenderer (block formulas, rendered as oMathPara on
      # a dedicated Formula paragraph) and InlineRenderers::StemRenderer
      # (inline stems, rendered as oMath runs inside the host paragraph).
      #
      # Conversion path: the stem's math model (Mml::V3::Math) → Plurimath
      # (its parser reads MathML text and builds its own Mml model) →
      # OMML → Omml model objects. What a stem is — a bare number, a
      # blank — is read from the math model itself. Every conversion step
      # degrades to nil on failure so callers can fall back to text
      # rendering.
      module MathConversion
        include ModelUtils

        MML = ::Mml::V3
        # Wrappers that may stand around a single number.
        NUMBER_WRAPPERS = [MML::Math, MML::Semantics, MML::Mrow, MML::Mstyle].freeze

        # The stem's math model: the math under the :math attribute
        # (semantic stem, singular or collection) or under its <semx>
        # children (presentation fmt-stem). nil when the stem carries none.
        def stem_math_model(stem)
          return nil unless stem.is_a?(Lutaml::Model::Serializable)

          if stem.class.attributes.key?(:math)
            math = Array(stem.math).first
            return math if math_model?(math)
          end

          if stem.class.attributes.key?(:semx)
            Array(stem.semx).each do |child|
              next unless child.class.attributes.key?(:math)

              math = Array(child.math).first
              return math if math_model?(math)
            end
          end
          nil
        end

        # The MathML text Plurimath reads for the stem: the math model's
        # serialization (the math library's input format), or the raw
        # MathML string a stem carries instead of a typed math attribute.
        def stem_mathml(stem)
          math = stem_math_model(stem)
          return math.to_xml if math

          extract_mathml_from_content(stem)
        end

        # Convert a MathML string into an Omml oMathPara model.
        # Returns nil when conversion fails (callers fall back to text).
        def omml_para_from_mathml(mathml_string)
          plurimath_formula = Plurimath::Mathml::Parser.new(mathml_string).parse
          omml_xml = plurimath_formula.to_omml
          return nil if omml_xml.nil? || omml_xml.empty?

          Omml.parse(omml_xml)
        rescue StandardError
          nil
        end

        # Convert a stem-shaped model element into inline OMML equation
        # models (Omml oMath children), suitable for appending to a
        # Uniword paragraph between text runs. Returns nil when the stem
        # carries no MathML, is blank, or the conversion fails.
        def inline_omath_models(stem)
          math = stem_math_model(stem)
          return nil if math && blank_math?(math)

          mathml = stem_mathml(stem)
          return nil if mathml.nil? || mathml.empty?

          cached_inline_omaths(mathml)
        rescue StandardError
          nil
        end

        # Plurimath plus Omml.parse cost ~26 ms a stem; ISO 2533 has 957
        # non-numeric stems but only 236 distinct ones (25.6 ms fresh,
        # 5.1 ms repeated). The oMath models are only serialized, so
        # paragraphs share them. Failures are cached too (nil).
        def cached_inline_omaths(mathml)
          @inline_omath_cache ||= {}
          return @inline_omath_cache[mathml] if @inline_omath_cache.key?(mathml)

          @inline_omath_cache[mathml] = build_inline_omaths(mathml)
        end

        def build_inline_omaths(mathml)
          omml_para = omml_para_from_mathml(mathml)
          return nil unless omml_para.is_a?(Omml::Models::OMathPara)

          omaths = omml_para.o_math.to_a
          omaths.empty? ? nil : omaths
        end

        # 1.17.0 parity: a stem whose math is a bare number renders as
        # plain text, not as an equation object. Returns the number when
        # the stem's math model reduces to one <mn> matching
        # NUMBER_PATTERN (signed, grouped, decimal), nil otherwise.
        def number_only_stem_text(stem)
          math_number_text(stem_math_model(stem))
        end

        # The number a math model reduces to: one <mn> matching
        # NUMBER_PATTERN through only math/semantics/mrow wrappers or an
        # mstyle carrying nothing but displaystyle; nil otherwise.
        def math_number_text(math)
          node = math
          node = single_math_child(node) while number_wrapper?(node)

          return nil unless node.is_a?(MML::Mn)

          number = Array(node.value).join.strip
          number if NUMBER_PATTERN.match?(number)
        rescue StandardError
          nil
        end

        private

        def math_model?(math)
          math.is_a?(MML::Math)
        end

        # A math model node's children in document order: the ordered
        # element walk when the parse recorded it, else the node's child
        # collections (the mml gem declares one *_value collection per
        # child element) in declaration order.
        def math_children(node)
          children = if ordered?(node)
                       each_ordered_element(node).filter_map do |type, obj|
                         obj if type == :element
                       end
                     else
                       child_attributes(node).flat_map { |attr| Array(node.public_send(attr)) }
                     end
          children.compact
        end

        def child_attributes(node)
          node.class.attributes.keys.select { |attr| attr.to_s.end_with?("_value") }
        end

        # The children that draw something: <mspace/> is spacing only.
        def visible_math_children(node)
          math_children(node).reject { |child| child.is_a?(MML::Mspace) }
        end

        def single_math_child(node)
          return nil unless node

          children = visible_math_children(node)
          children.one? ? children.first : nil
        end

        # A wrapper with one visible child, to be looked through. An
        # mstyle with any other attribute set (mathcolor, scriptlevel,
        # ...) changes rendering, so it is not a bare-number wrapper.
        def number_wrapper?(node)
          return false unless NUMBER_WRAPPERS.any? { |klass| node.is_a?(klass) }
          return false if node.is_a?(MML::Mstyle) && styled_mstyle?(node)

          visible_math_children(node).one?
        end

        def styled_mstyle?(mstyle)
          mstyle.class.attributes.each_key.any? do |attr|
            next false if attr == :displaystyle || attr.to_s.end_with?("_value")

            set?(mstyle.public_send(attr))
          end
        end

        def set?(value)
          value.is_a?(Array) ? !value.compact.empty? : !value.to_s.empty?
        end

        # Math with no text content (an empty <mi/>) would convert to an
        # empty oMath and drop the stem; callers fall back to text.
        def blank_math?(math)
          math_text(math).strip.empty?
        end

        # The text a math model carries: its leaf token values (the
        # <mn>, <mi>, <mo>, <mtext> values) in document order.
        def math_text(node)
          return "" unless node.is_a?(Lutaml::Model::Serializable)

          own = %i[value text content].filter_map do |attr|
            next unless node.class.attributes.key?(attr)

            Array(node.public_send(attr)).grep(String).join
          end
          own.join + math_children(node).map { |child| math_text(child) }.join
        end

        # Some stems carry the MathML as a raw string under :content,
        # :text, or :value instead of a typed math attribute.
        def extract_mathml_from_content(node)
          return nil unless node.is_a?(Lutaml::Model::Serializable)

          [:content, :text, :value].each do |attr|
            next unless node.class.attributes.key?(attr)

            val = node.public_send(attr)
            return val if val.is_a?(String) && val.include?("<math")
          end
          nil
        end
      end
    end
  end
end
