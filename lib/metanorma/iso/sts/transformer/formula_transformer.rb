# frozen_string_literal: true

# Delegates to the shared engine (metanorma-document 0.5.15, Metanorma::Document::Sts)
# per metanorma-iso#1760 / metanorma-document#165. The engine class is
# registry-wired (context.build) and resolves neutral by default.

module Metanorma
  module Iso
    module Sts
      module Transformer
        class FormulaTransformer < Metanorma::Document::Sts::Transformer::FormulaTransformer
          def transform(source_formula)
            formula = super
            formula.specific_use = "unnumbered" if source_formula.unnumbered
            formula
          end
        end
      end
    end
  end
end
