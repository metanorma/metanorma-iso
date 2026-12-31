# frozen_string_literal: true

require "moxml"

module Metanorma
  module Iso
    module Docx
      # Bridge the converter protocol used by Standoc and Collection to the
      # ISO processor. Collection transports each member inside an HTML body
      # before handing the combined fragments to a fresh converter. Keep the
      # presentation XML intact so Uniword renders the members in one package.
      class Converter
        attr_reader :options, :tempfile_cache
        attr_accessor :wordcoverpage, :wordintropage

        def initialize(options)
          @options = options
        end

        def convert_init(_xml, _filename, _debug)
          @tempfile_cache = []
        end

        def convert1(document, _filename, _dir)
          "<html><body>#{document.root.to_xml}</body></html>"
        end

        def postprocess_cleanup(fragment)
          fragment
        end

        def convert(filename, xml = nil, _debug = nil, output = nil)
          output ||= "#{filename.sub(/(?:\.presentation)?\.xml\z/i, '')}.docx"
          source = Moxml.new.parse(xml, strict: false) if xml
          Metanorma::Iso::Processor.new.output(source, filename, output, :doc, options)
        end
      end
    end
  end
end
