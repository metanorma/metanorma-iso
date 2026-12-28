# frozen_string_literal: true

# Delegates to the shared engine (metanorma-document 0.5.15, Metanorma::Document::Sts)
# per metanorma-iso#1760 / metanorma-document#165. The engine class is
# registry-wired (context.build) and resolves neutral by default.

module Metanorma
  module Iso
    module Sts
      module Transformer
        class QuoteTransformer < Metanorma::Document::Sts::Transformer::QuoteTransformer
          private

          # The engine's attribution extraction reads paragraphs through
          # the core RenderedTextExtractor, so apply the ISO typography
          # to the attribution text here.
          def attribution_of(source_quote)
            attrib = super
            return nil unless attrib

            attrib.content = Array(attrib.content).map { |t| NbspProcessor.process(t.to_s) }
            attrib
          end
        end
      end
    end
  end
end
