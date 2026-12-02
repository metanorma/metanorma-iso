# frozen_string_literal: true

require "uniword"
require "metanorma/iso/document"

module IsoDoc
  module Iso
    module Docx
      # Reads the front matter and Table 1 of a classic ISO OSD DOCX.
      class Importer
        autoload :Reader, "isodoc/iso/docx/importer/reader"
        autoload :FrontMatter, "isodoc/iso/docx/importer/front_matter"
        autoload :Table, "isodoc/iso/docx/importer/table"

        def import(path)
          reader = Reader.new(path)
          document = FrontMatter.new(reader).build
          sections = Table.new(reader.body).build
          document.sections = sections if sections
          document
        end
      end
    end
  end
end
