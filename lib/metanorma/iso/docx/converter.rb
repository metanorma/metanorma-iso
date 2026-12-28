# frozen_string_literal: true

module Metanorma
  module Iso
    module Docx
      # The Word converter the legacy converter protocol answers to
      # (+convert(filename, xml, debug, output)+): it hands the presentation
      # XML file (or string) to the ISO processor, which renders the
      # document model with Uniword. Documents only — a collection has no
      # combined Word output (HTML and Word are separate renderers).
      class Converter
        attr_reader :options

        def initialize(options)
          @options = options
        end

        def convert(filename, xml = nil, _debug = nil, output = nil)
          output ||= "#{filename.sub(/(?:\.presentation)?\.xml\z/i, '')}.docx"
          Metanorma::Iso::Processor.new.output(xml, filename, output, :doc, options)
        end
      end
    end
  end
end
