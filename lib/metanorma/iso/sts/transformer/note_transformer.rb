# frozen_string_literal: true

# Delegates to the shared engine (metanorma-document 0.5.15, Metanorma::Document::Sts)
# per metanorma-iso#1760 / metanorma-document#165. The engine class is
# registry-wired (context.build) and resolves neutral by default.

module Metanorma
  module Iso
    module Sts
      module Transformer
        class NoteTransformer < Metanorma::Document::Sts::Transformer::NoteTransformer
          WARNING_TYPES = %w[caution danger safety-precautions warning].freeze

          # Guidelines 5.6 use WARNING for safety notices and NOTE for
          # other admonitions. Keep the warning designation and type paired.
          def transform(source_note)
            model = super
            return model unless model.is_a?(::Sts::NisoSts::NonNormativeNote) &&
              warning_admonition?(source_note)

            model.content_type = "warning"
            model
          end

          def designation_label(source, kind)
            NbspProcessor.process(super)
          end

          private

          def admonition_label(source)
            warning_admonition?(source) ? "WARNING" : "NOTE"
          end

          def warning_admonition?(source)
            source.is_a?(admonition_block_class) &&
              WARNING_TYPES.include?(attribute_string(source, :type)&.downcase)
          end
        end
      end
    end
  end
end
