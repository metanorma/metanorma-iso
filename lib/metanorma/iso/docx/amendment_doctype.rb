# frozen_string_literal: true

module Metanorma
  module Iso
    module Docx
      # Decides whether a document is an amendment-style document from its
      # bibdata doctype. The classic converter ran these documents with
      # suppressed heading numbers and no table of contents
      # (metanorma-iso#1728).
      module AmendmentDoctype
        DOCTYPES = %w[amendment technical-corrigendum].freeze

        module_function

        def amendment?(model)
          ext = extension(model)
          return false unless attribute?(ext, :doctype)

          DOCTYPES.include?(ext.doctype.content.to_s.strip.downcase)
        end

        def extension(model)
          bib = model.bibdata if attribute?(model, :bibdata)
          bib.ext if attribute?(bib, :ext)
        end

        def attribute?(object, name)
          return false if object.nil?

          if object.is_a?(Lutaml::Model::Serializable)
            object.class.attributes.key?(name)
          else
            object.class.method_defined?(name)
          end
        end
      end
    end
  end
end
