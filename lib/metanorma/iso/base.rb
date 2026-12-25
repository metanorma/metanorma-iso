require "date"
require "json"
require "pathname"
require "open-uri"
require "isodoc"
require "fileutils"
require_relative "processor"

module Metanorma
  module Iso
    class Converter < Standoc::Converter
      XML_ROOT_TAG = "iso-standard".freeze
      XML_NAMESPACE = "https://www.metanorma.org/ns/iso".freeze

      def requirements_processor
        ::Metanorma::Requirements::Iso
      end

      # HTML comes from the document-model engine (metanorma-core); the
      # old IsoDoc HTML converter and its "alt" variant are removed.
      def html_converter(node)
        Metanorma::Core::Isodoc.create(
          :iso, presxml: false, html_engine: :document,
                lang: node&.attr("language") || "en",
                script: (node && html_extract_attributes(node)[:script]) ||
                  "Latn",
                fonts: document_fonts(node)
        )
      end

      def doc_converter(node)
        template = node.attr("iso-word-template")
        stage = node.attr("status") || node.attr("docstage") || "60"
        stage = stage.to_s.strip.split(".").first.to_s.strip
        template = :simple if template == "simple" ||
          (template != "dis" && /\A[0-3]\d\z/.match?(stage))
        IsoDoc::Iso::Docx::Adapter.new(template: template || :dis)
      end

      def doc_extract_attributes(node)
        super.merge(isowordtemplate: node.attr("iso-word-template"),
                    isowordbgstripcolor: node.attr("iso-word-bg-strip-color"))
      end

      def pdf_converter(node)
        return nil if node.attr("no-pdf")

        IsoDoc::Iso::PdfConvert.new(pdf_extract_attributes(node))
      end

      def sts_converter(node)
        return nil if node.attr("no-pdf")

        IsoDoc::Iso::StsConvert.new(html_extract_attributes(node))
      end

      def presentation_xml_converter(node)
        IsoDoc::Iso::PresentationXMLConvert
          .new(html_extract_attributes(node)
          .merge(output_formats: ::Metanorma::Iso::Processor.new.output_formats))
      end

      def init(node)
        super
        @amd = %w(amendment technical-corrigendum).include? doctype(node)
        @vocab = node.attr("docsubtype") == "vocabulary"
        @validate_years = node.attr("validate-years")
      end

      def toc_default
        { word_levels: 3, html_levels: 2, pdf_levels: 3 }
      end

      def ol_attrs(node)
        ret = super
        # The depth-based numbering style overrides the semantic type, but
        # the list-suppression types (nobullet/no-bullet/none) must pass
        # through to the renderers (metanorma-pdfa#103).
        ret.delete(:type) unless %w(nobullet no-bullet none).include?(ret[:type].to_s)
        ret
      end

      def admonition_name(node)
        name = super
        a = node.attr("type") and ["editorial"].each do |t|
          name = t if a.casecmp(t).zero?
        end
        name
      end

      DOCUMENT_SCHEMES = [1951, 1972, 1979, 1987, 1989, 2012, 2013, 2024].freeze

      def document_scheme(node)
        r = node.attr("document-scheme") and return r
        r = node.attr("copyright-year")&.to_i or return DOCUMENT_SCHEMES[-1]
        DOCUMENT_SCHEMES.each_index do |i|
          i.zero? and next
          r < DOCUMENT_SCHEMES[i] and return DOCUMENT_SCHEMES[i - 1].to_s
        end
        DOCUMENT_SCHEMES[-1]
      end

      def outputs(node, ret)
        File.open("#{@filename}.xml", "w:UTF-8") { |f| f.write(ret) }
        presentation_xml_converter(node).convert("#{@filename}.xml")
        html_converter(node).convert("#{@filename}.presentation.xml",
                                     nil, false, "#{@filename}.html")
        doc_converter(node).convert("#{@filename}.presentation.xml",
                                    "#{@filename}.doc")
        pdf_converter(node)&.convert("#{@filename}.presentation.xml",
                                     nil, false, "#{@filename}.pdf")
        # sts_converter(node)&.convert(@filename + ".xml")
      end
    end
  end
end
