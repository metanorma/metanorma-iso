# frozen_string_literal: true

module Metanorma
  module Iso
    module Validation
      module Rules
        # Shared plurimath inspection for stem-content rules (ISO_143,
        # ISO_144). StyleRule strips stems from the prose text it lints
        # (+prose_exclusions+), so math-content rules walk the stem
        # elements themselves and inspect their content: plurimath — the
        # Metanorma math ecosystem parser — parses both the AsciiMath
        # source and the MathML a stem stores, making stem semantics
        # inspectable at the AST level.
        #
        # Extraction reads the stem's stored content in canonical
        # preference order: the AsciiMath source text when present, else
        # the MathML model's own XML serialization. Parsing is lazy
        # (plurimath is required at first use, the way
        # metanorma-document's native-models integration requires it)
        # and never raises: an unavailable parser or an unparseable stem
        # yields no findings, so the rules degrade to silence instead of
        # guessing at source they cannot read.
        module StemMath
          # Semantic stem carriers: the inline <stem> element and the
          # <stem> of a <formula> block. The rendered <fmt-stem> is the
          # presentation form of the same math and duplicates the
          # semantic stem, so it is not walked: it would double-report.
          STEM_CLASSES = [
            Metanorma::Document::Components::Inline::StemInlineElement,
            Metanorma::Document::Components::TextElements::StemElement,
          ].freeze

          # Yield every stem element in the document, from the per-run
          # instance index: the stem rules share one traversal instead of
          # each walking the tree per stem class.
          def each_stem(context, &block)
            STEM_CLASSES.each do |klass|
              context.walk_cache.instances_of(context.root, klass).each(&block)
            end
          end

          # The stem's stored math as [kind, payload], resolved once per
          # run ({WalkCache#stem_source}); nil when the stem stores none
          # or when it is ruled out without serializing — a MathML model
          # whose only content is numeric tokens
          # ({#numeric_only_math_model?}). A rule that can rule a stem out
          # from the source alone reads this and never asks for the
          # formula.
          def stem_source(context, stem)
            context.walk_cache.stem_source(stem) { inspectable_math_source(stem) }
          end

          def inspectable_math_source(stem)
            # The math content stored on a stem, as [kind, payload]: kind
            # is :asciimath or :mathml, payload is the string plurimath
            # parses. AsciiMath is preferred: it is the canonical authored
            # source; MathML is the fallback for stems stored rendered.
            asciimath = stem_asciimath_source(stem)
            return [:asciimath, asciimath] unless asciimath.nil? || asciimath.empty?

            math = stem_math_model(stem)
            return nil unless math
            return nil if numeric_only_math_model?(math)

            [:mathml, math.to_xml]
          end

          # The MathML model's attribute for its mn tokens.
          MN_VALUE = :mn_value

          # True when the model's only content is numeric mn tokens: the
          # serialization would carry numbers and nothing else, which is
          # what {#numeric_only_mathml?} reads the slow way — serializing
          # each stem was the larger half of the stem rules' remaining
          # wall. Decided from the model, so anything unexpected — any
          # other token or container present — keeps the stem
          # inspectable.
          def numeric_only_math_model?(math)
            math.is_a?(Lutaml::Model::Serializable) &&
              walkable_attribute_names(math.class).all? do |name|
                value = math.public_send(name)
                next true if value.nil? || (value.respond_to?(:empty?) && value.empty?)

                name == MN_VALUE && numeric_tokens?(value)
              end
          end

          def numeric_tokens?(tokens)
            Array(tokens).all? do |token|
              numeric_text?(token.value) && content_free?(token)
            end
          end

          # The token's text. Its value is a run collection on these models,
          # and the serialization carries the runs joined — so they are
          # joined here before the number test.
          def numeric_text?(value)
            NUMERIC_MATHML_TEXT.match?(Array(value).map(&:to_s).join.strip)
          end

          # A token with no element children of its own (an mn carrying an
          # mglyph or malignmark is not a plain number).
          def content_free?(node)
            walkable_attribute_names(node.class).all? do |name|
              value = node.public_send(name)
              value.nil? || (value.respond_to?(:empty?) && value.empty?)
            end
          end

          # The stem's parsed plurimath formula, built once per run
          # ({WalkCache#stem_formula}): both stem rules read the same AST.
          # nil when the stem stores no math, when the stored math provably
          # carries nothing a stem rule inspects (see
          # {#numeric_only_mathml?}), or when plurimath cannot parse it.
          def stem_formula(context, stem)
            source = stem_source(context, stem)
            return nil unless source && inspectable_source?(source)

            context.walk_cache.stem_formula(stem) { parse_stem(*source) }
          end

          # A MathML payload whose every text node is a number (or blank)
          # holds no identifier symbol: nothing the stem rules inspect.
          # Table-heavy documents store one numeric stem per cell, and
          # parsing those with plurimath was most of the model validator's
          # wall on them. Anything else — a letter, an operator, a text
          # node — keeps the stem inspectable.
          NUMERIC_MATHML_TEXT =
            /\A[-+−]?(?:\d[\d,]*)?(?:\.\d+)?(?:[eE][-+]?\d+)?\z/

          def inspectable_source?(source)
            source[0] != :mathml || !numeric_only_mathml?(source[1])
          end

          def numeric_only_mathml?(payload)
            # Text nodes are what follows ">" in each "<"-delimited segment
            # of the serialization; a linear scan (the equivalent regex is
            # polynomial on runs of ">"). Anything unusual — an attribute
            # value carrying ">", a stray character — yields a non-number
            # and keeps the stem inspectable.
            texts = payload.split("<").map { |segment| segment.partition(">").last }
            texts.all? do |text|
              stripped = text.strip
              stripped.empty? || NUMERIC_MATHML_TEXT.match?(stripped)
            end
          end

          # Parse a stored stem source into a Plurimath AST, or nil when
          # plurimath is unavailable or the source does not parse.
          def parse_stem(kind, payload)
            require "plurimath"
            Plurimath::Math.parse(payload, kind)
          rescue StandardError, LoadError
            nil
          end

          private

          # The AsciiMath source of a stem, or nil. Inline stems carry a
          # collection of AsciimathElement (text-mapped); formula-block
          # stems carry a single Asciiml (value-mapped).
          def stem_asciimath_source(stem)
            source = stem.asciimath
            if source.is_a?(Metanorma::Document::Components::TextElements::Asciiml)
              return source.value
            end

            Array(source).filter_map do |element|
              element.text if element.is_a?(
                Metanorma::Document::Components::Inline::AsciimathElement
              )
            end.first
          end

          # The MathML model of a stem: SemanticMathElement instances on
          # inline stems, Mml::V3::Math on formula-block stems — both
          # serialize through #to_xml.
          def stem_math_model(stem)
            Array(stem.math).first
          end
        end
      end
    end
  end
end
