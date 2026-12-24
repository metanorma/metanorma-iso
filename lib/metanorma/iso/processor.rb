require "metanorma/processor"

module Metanorma
  module Iso
    class Processor < Metanorma::Processor
      @word_locks_guard = Mutex.new
      @word_locks = {}
      @word_outputs_done = {}

      class << self
        attr_reader :word_outputs_done

        # One mutex per Word target path, shared by every processor
        # instance (compile may build more than one).
        def word_output_lock(target)
          @word_locks_guard.synchronize do
            @word_locks[File.expand_path(target)] ||= Mutex.new
          end
        end
      end

      def initialize # rubocop:disable Lint/MissingSuper
        @short = :iso
        @input_format = :asciidoc
        @asciidoctor_backend = :iso
      end

      def output_formats
        super.merge(
          html: "html",
          doc: "docx",
          docx: "docx",
          pdf: "pdf",
          sts: "sts.xml",
          isosts: "iso.sts.xml",
          sts_html: "sts.html",
        )
      end

      def version
        "Metanorma::Iso #{Metanorma::Iso::VERSION}"
      end

      def fonts_manifest
        {
          "Cambria" => nil,
          "Cambria Math" => nil,
          "Times New Roman" => nil,
          "Source Han Sans" => nil,
          "Source Han Sans Normal" => nil,
          "Courier New" => nil,
          "Inter" => nil,
        }
      end

      # Register the native metanorma-document STS transformer for the
      # +:isosts+ leg (the OIML engine ported to Metanorma::Iso::Sts).
      # This is the production path; METANORMA_ISO_NATIVE_STS=0 rolls back
      # to mnconvert. NISO +:sts+ stays on mnconvert, whose emission the
      # OutputSanitizer repairs to schema-valid NISO STS.
      def document_transformers
        {
          isosts: {
            reader: Metanorma::Iso::Document::Root,
            transformer: Metanorma::Iso::Sts::Transformer::Standard,
            strip_default_namespace: true,
            post_process: lambda do |xml, _transformer, _options|
              # processing-meta is valid per the delivery-gate schema
              # (NISO STS extended-1.2 MathML3).
              Metanorma::Iso::Sts.inject_namespaces(xml)
                .then { |x| Metanorma::Iso::Sts.inject_processing_meta(x) }
                .then { |x| Metanorma::Iso::Sts.fix_lang_attribute(x) }
                .then { |x| Metanorma::Iso::Sts.inject_term_entry_type(x) }
            end,
          },
        }
      end

      def use_presentation_xml(ext)
        return false if ext == :sts_html
        return true if %i[sts isosts doc docx].include?(ext)

        super
      end

      def output(isodoc_node, inname, outname, format, options = {})
        options_preprocess(options)
        case format
        when :html
          output_html(isodoc_node, inname, outname, options)
        when :doc, :docx
          output_word(isodoc_node, inname, outname, options)
        when :pdf
          IsoDoc::Iso::PdfConvert.new(options)
            .convert(inname, isodoc_node, nil, outname)
        when :sts
          IsoDoc::Iso::StsConvert.new(options)
            .convert(inname, isodoc_node, nil, outname)
        when :sts_html
          output_sts_html(isodoc_node, inname, outname)
        when :isosts
          if Metanorma::Iso::Sts.enabled?
            # native metanorma-document transformer via the base-class
            # document_transformers driver (default)
            super
          else
            # rollback: mnconvert (METANORMA_ISO_NATIVE_STS=0)
            IsoDoc::Iso::IsoStsConvert.new(options)
              .convert(inname, isodoc_node, nil, outname)
          end
        when :presentation
          IsoDoc::Iso::PresentationXMLConvert.new(options)
            .convert(inname, isodoc_node, nil, outname)
        else
          super
        end
      end

      private

      def output_html(isodoc_node, inname, outname, options)
        fonts = { body: options[:bodyfont], header: options[:headerfont],
                  monospace: options[:monospacefont] }.compact
        Metanorma::Core::Isodoc.create(
          options[:supplied_type] || :iso,
          presxml: false,
          html_engine: :document,
          lang: options[:language] || "en",
          script: options[:script] || "Latn",
          fonts: fonts.empty? ? nil : fonts,
        ).convert(inname, isodoc_node, nil, outname)
      end

      # :doc and :docx write the same .docx. Compile runs both (by default,
      # or when both are asked for) on a worker pool, so the two runs take
      # one lock per target file, and the second skips a conversion the
      # first already made from the same presentation XML file.
      def output_word(isodoc_node, inname, outname, options)
        target = docx_outname(outname)
        key = word_output_key(isodoc_node, inname, target, options)
        # Metanorma::Iso::Processor, not self.class: subclasses (en) share
        # the same locks and record.
        registry = Metanorma::Iso::Processor
        registry.word_output_lock(target).synchronize do
          next if key && registry.word_outputs_done[key] && File.exist?(target)

          convert_word(isodoc_node, inname, target, options)
          registry.word_outputs_done[key] = true if key
        end
      end

      def convert_word(isodoc_node, inname, target, options)
        # When use_presentation_xml returns true, isodoc_node is nil
        # and inname is the presentation XML file path.
        xml_input = isodoc_node ? isodoc_node.to_xml : inname
        template = resolve_docx_template(xml_input, options)
        IsoDoc::Iso::Docx::Adapter.new(template: template)
          .convert(xml_input, target)
      end

      # Identity of one Word conversion: the target, the presentation XML
      # file and its mtime, and the template choice. nil (never skipped)
      # when the input is an in-memory node rather than a file.
      def word_output_key(isodoc_node, inname, target, options)
        return nil if isodoc_node || inname.nil? || !File.file?(inname)

        [File.expand_path(target), File.expand_path(inname),
         File.mtime(inname).to_f, options[:isowordtemplate]]
      end

      # :doc is another name for :docx: the file is always a DOCX package
      # with a .docx name, never DOCX content under .doc (or .mht/.mhtml,
      # which the adapter would also render as MHTML).
      def docx_outname(outname)
        ext = File.extname(outname)
        return outname unless IsoDoc::Iso::Docx::Adapter::MHTML_EXTENSIONS
          .include?(ext.downcase)

        "#{outname.delete_suffix(ext)}.docx"
      end

      def output_sts_html(isodoc_node, inname, outname)
        # PXML → ISO-STS XML → branded HTML. Consumes the presentation
        # XML (semantic), not the isodoc-rendered node — the native
        # transformer reads the typed IsoDocument::Root directly.
        # The compile layer hands the semantic XML over as a String;
        # isodoc hands off by file path (nil) or parsed node.
        pxml = case isodoc_node
               when String then isodoc_node
               when nil then File.read(inname)
               else isodoc_node.to_xml
               end
        sts_xml = Metanorma::Iso::Sts.convert(pxml)
        html = Metanorma::Iso::Sts.render_html(sts_xml)
        File.write(outname, html)
      end

      # Resolve DOCX template type. Priority:
      #   1. Explicit :isowordtemplate option ("dis" or "simple")
      #   2. Auto-detect from document stage in bibdata
      #      - Stages 40-60, 90 → :dis
      #      - Stages 00-30     → :simple
      #   3. Default → :dis
      def resolve_docx_template(isodoc_node, options)
        wordtemplate = options[:isowordtemplate]

        # Extract stage from XML bibdata
        xml = isodoc_node.respond_to?(:to_xml) ? isodoc_node.to_xml : isodoc_node.to_s
        xml = File.read(xml, encoding: "utf-8") if File.file?(xml)
        stage = Nokogiri::XML(xml, &:huge)
          .at("//*[local-name()='bibdata']/*[local-name()='status']/*[local-name()='stage']")&.text
        # "20.20" or " 30 " -> "20" / "30": drop whitespace and the substage
        stage = stage.to_s.strip.split(".").first.to_s.strip

        if wordtemplate == "simple" ||
            (wordtemplate != "dis" && /\A[0-3]\d\z/.match?(stage))
          :simple
        else
          :dis
        end
      end
    end
  end
end
