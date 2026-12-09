# frozen_string_literal: true

module Metanorma
  module Iso
    module Validation
      module Rules
        # ISO_31: document must contain a Terms & definitions section
        # (sections/terms).
        class TermsPresenceRule < Base
          code "ISO_31"

          policy category: "Document structure",
                 rule: "the document must contain a Terms and definitions clause",
                 source: :directives, directives: "16.3",
                 mn_category: :structure
          # Amendments and technical corrigenda are not freestanding
          # standards; the full-standard structure contract does not
          # apply to them (metanorma/metanorma-pdfa#130).
          exempt_doctypes "amendment", "technical-corrigendum"

          def applicable?(context)
            !context.root.nil? && !context.state.amd
          end

          def check(context)
            return [] unless context.root.sections
            return [] unless Array(context.root.sections.terms).empty?

            [build_issue(location: "IsoSections", params: [])]
          end
        end
      end
    end
  end
end
