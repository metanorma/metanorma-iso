# frozen_string_literal: true

require "uniword"
require "metanorma-utils"
require "metanorma/iso/document"

module IsoDoc
  module Iso
    module Docx
      # Reads the front matter and Table 1 of a classic ISO OSD DOCX.
      class Importer
        autoload :Reader, "isodoc/iso/docx/importer/reader"
        autoload :FrontMatter, "isodoc/iso/docx/importer/front_matter"
        autoload :Table, "isodoc/iso/docx/importer/table"
        autoload :Defects, "isodoc/iso/docx/importer/defects"
        autoload :Revisions, "isodoc/iso/docx/importer/revisions"

        # Known OSD content defects are logged to +log+, never fixed.
        attr_reader :log

        def initialize(log: Metanorma::Utils::Log.new)
          @log = log
        end

        def import(path)
          reader = Reader.new(path)
          document = FrontMatter.new(reader).build
          table = Table.new(reader)
          sections = table.build
          document.sections = sections if sections
          # Defect checks use the accepted text before revisions become inline marks.
          Defects.new(reader, log).check(document)
          Revisions.new(reader).attach(document, table.revision_cells)
        end
      end
    end
  end
end
