# frozen_string_literal: true

require "relaton/iso"

module Metanorma
  module Iso
    module Document
      # The document type of the Relaton ISO bibliographic item. The
      # model carries one doctype; a serialized document may list several
      # (the type code and a localized display name), so the code — the
      # entry in Relaton's doctype vocabulary — is the one read.
      module Doctype
        module_function

        def code(bibdata)
          return nil unless bibdata.is_a?(::Relaton::Bib::ItemData)

          entries = Array(bibdata.ext&.doctype)
          entry = entries.find do |doctype|
            ::Relaton::Iso::Doctype::TYPES.include?(doctype.content.to_s.strip.downcase)
          end || entries.first
          value = entry&.content.to_s.strip
          value.empty? ? nil : value
        end
      end
    end
  end
end
