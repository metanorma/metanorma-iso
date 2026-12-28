# frozen_string_literal: true

require "relaton/bib"

module Metanorma
  module Iso
    module Document
      # The language a Relaton bibliographic item renders in. Relaton
      # lists the item's languages without a "current" marker: the
      # rendering language is the one the caller renders for (+preferred+,
      # the compile's language), else the first language listed.
      module Language
        DEFAULT = "en"

        module_function

        def code(bibdata, preferred: nil)
          languages = Array(bibdata.language) if bibdata.is_a?(::Relaton::Bib::ItemData)
          languages ||= []
          return preferred if preferred && languages.include?(preferred)

          languages.first || preferred || DEFAULT
        end
      end
    end
  end
end
