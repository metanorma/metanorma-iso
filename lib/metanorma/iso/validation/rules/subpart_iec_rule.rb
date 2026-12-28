# frozen_string_literal: true

module Metanorma
  module Iso
    module Validation
      module Rules
        # ISO_16: subpart (docidentifier matching /-\d+-\d+/) is only valid
        # on IEC documents. Flags when an ISO docid has a subpart pattern
        # but no IEC publisher. ISO/IEC DIR 2, 11.4.
        class SubpartIecRule < Base
          code "ISO_16"

          policy category: "Document structure",
                 rule: "subpart numbering is valid only on IEC documents",
                 source: :directives, directives: "11.4",
                 mn_category: :structure
          # Amendments and technical corrigenda are not freestanding
          # standards; the full-standard structure contract does not
          # apply to them (metanorma/metanorma-pdfa#130).
          exempt_doctypes "amendment", "technical-corrigendum"

          SUBPART_PATTERN = /-\d+-\d+/.freeze

          def applicable?(context)
            !context.root.nil? && !context.root.bibdata.nil?
          end

          def check(context)
            docid = find_docidentifier(context.root.bibdata, "ISO")
            return [] unless docid
            return [] unless subpart?(docid)
            return [] if iec_publisher?(context.root.bibdata)

            [build_issue(location: model_location(docid), params: [])]
          end

          private

          def subpart?(docid)
            value = docid_value(docid)
            return false if value.nil?

            SUBPART_PATTERN.match?(value)
          end

          def docid_value(docid)
            value = if docid.class.method_defined?(:value)
                      docid.value
                    else
                      docid.content
                    end
            value.to_s
          end
        end
      end
    end
  end
end
