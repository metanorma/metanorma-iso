# frozen_string_literal: true

require "relaton/bib"

module Metanorma
  module Iso
    module Document
      # The stage of the Relaton bibliographic item. The model carries one
      # stage; a serialized document may list several (the numeric code, the
      # localized name and the first-page/cover-page forms), so the code —
      # the numeric entry — is the one read.
      module Stage
        CODE = /\A\d+(?:\.\d+)?\z/
        private_constant :CODE

        module_function

        # The Relaton::Bib::Status::Stage carrying the stage code.
        def of(bibdata)
          return nil unless bibdata.is_a?(::Relaton::Bib::ItemData)

          stages = Array(bibdata.status&.stage)
          stages.find { |stage| stage.content.to_s.strip.match?(CODE) } || stages.first
        end
      end
    end
  end
end
