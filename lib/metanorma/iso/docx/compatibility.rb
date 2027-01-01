# frozen_string_literal: true

require "metanorma/iso/docx"

# Released flavors still subclass the ISO adapter through these names.
module IsoDoc
  module Iso
    Docx = Metanorma::Iso::Docx
    DocxStyleMapping = Docx::StyleMapping
    DocxTemplates = Docx::Templates

    def self.default_docx_template
      Docx.default_docx_template
    end
  end
end
