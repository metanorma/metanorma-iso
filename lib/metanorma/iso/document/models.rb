# frozen_string_literal: true

# Model tree only — no Registers.setup, no flavor-table registration.
# Downstream flavors (itu/ogc/iec) that subclass Iso::* models require
# this file so they get the classes and the IsoDocument alias without
# installing ISO's global type substitutions (which would alter their
# own document parsing).
module Metanorma
  module Iso
  end
end

require "metanorma/document"
require "metanorma/standoc"

module Metanorma
  module Iso::Document
    autoload :AnnotationContainer, "#{__dir__}/annotation_container"
    autoload :Blocks, "#{__dir__}/blocks"
    autoload :Boilerplate, "#{__dir__}/boilerplate"
    autoload :Committee, "#{__dir__}/committee"
    autoload :DefinitionSection, "#{__dir__}/definition_section"
    autoload :DdElement, "#{__dir__}/dd_element"
    autoload :Doctype, "#{__dir__}/doctype"
    autoload :Edition, "#{__dir__}/edition"
    autoload :Language, "#{__dir__}/language"
    autoload :LiteralBlock, "#{__dir__}/literal_block"
    autoload :ParagraphBlock, "#{__dir__}/paragraph_block"
    autoload :Root, "#{__dir__}/root"
    autoload :Sections, "#{__dir__}/sections"
    autoload :Stage, "#{__dir__}/stage"
    autoload :Terms, "#{__dir__}/terms"
  end
end

module Metanorma
  existing = defined?(Metanorma::IsoDocument) && Metanorma::IsoDocument
  if !existing.equal?(Metanorma::Iso::Document)
    Metanorma.send(:remove_const, :IsoDocument) if existing
    IsoDocument = Metanorma::Iso::Document
  end
end
