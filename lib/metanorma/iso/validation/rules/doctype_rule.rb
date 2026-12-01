# frozen_string_literal: true

module Metanorma
  module Iso
    module Validation
      module Rules
        # ISO_5: doctype must be one of the recognised ISO/Metanorma document
        # types. Rule reads from context.state.doctype (already populated by
        # the validator's content_validate which sets @doctype from
        # //bibdata/ext/doctype).
        class DoctypeRule < Base
          code "ISO_5"

          policy category: "Document structure",
                 rule: "doctype must be a recognised ISO document type",
                 source: :directives, directives: "3.1",
                 mn_category: :structure
          # Amendments and technical corrigenda are not freestanding
          # standards; the full-standard structure contract does not
          # apply to them (metanorma/metanorma-pdfa#130).
          exempt_doctypes "amendment", "technical-corrigendum"

          ALLOWED_DOCTYPES = %w[
            international-standard
            technical-specification
            technical-report
            publicly-available-specification
            international-workshop-agreement
            guide
            amendment
            technical-corrigendum
            committee-document
            addendum
            supplement
            extract
            recommendation
          ].freeze

          def applicable?(context)
            context.state && !context.state.amd
          end

          def check(context)
            doctype = context.state.doctype
            return [] if doctype.nil? || doctype.to_s.empty?
            return [] if ALLOWED_DOCTYPES.include?(doctype)

            [build_issue(location: nil, params: [doctype])]
          end
        end
      end
    end
  end
end