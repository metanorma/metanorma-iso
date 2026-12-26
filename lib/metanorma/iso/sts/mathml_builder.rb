# frozen_string_literal: true

# MathML passthrough helper.
#
# mnconvert (the production Metanorma→STS converter) copies MathML
# verbatim into <inline-formula>. The stem-bearing typed model nodes
# already carry their MathML as an Mml::V3::Math model, so the math
# passes through structurally into Sts::NisoSts::InlineFormula — no
# markup strings.
module Metanorma
  module Iso
    module Sts
      module MathmlBuilder
        module_function

        # Builds the math model from a stem-bearing typed model node.
        # Handles StemInlineElement (.math), StemBlockElement (.math),
        # and FmtStemElement (.semx[].math). Returns nil when the node
        # carries no MathML — callers should silently drop the formula
        # in that case (mnconvert's behavior).
        def math_from_stem(stem_node)
          math_el = first_math_element(stem_node)
          math_el.is_a?(Mml::V3::Math) ? math_el : nil
        end

        # Wraps the stem's MathML in an InlineFormula for use inside
        # paragraphs and table cells. Returns nil if the stem carries no
        # MathML.
        def inline_formula_from_stem(stem_node, klass: ::Sts::NisoSts::InlineFormula)
          math = math_from_stem(stem_node)
          return nil unless math

          klass.new(math: math)
        end

        def first_math_element(stem_node)
          if stem_node.is_a?(Metanorma::Document::Components::Inline::FmtStemElement)
            Array(stem_node.semx).flat_map { |semx| Array(semx.math) }.first
          elsif stem_node.respond_to?(:math)
            Array(stem_node.math).first
          end
        end
      end
    end
  end
end
