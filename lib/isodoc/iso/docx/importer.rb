# frozen_string_literal: true

require "uniword"
require "metanorma/iso/document"

module IsoDoc
  module Iso
    module Docx
      # Reads the front matter of a classic ISO OSD DOCX into the ISO model.
      class Importer
        autoload :Reader, "isodoc/iso/docx/importer/reader"
        autoload :FrontMatter, "isodoc/iso/docx/importer/front_matter"

        def import(path)
          FrontMatter.new(Reader.new(Uniword::Docx::Package.from_file(path))).build
        end
      end
    end
  end
end
