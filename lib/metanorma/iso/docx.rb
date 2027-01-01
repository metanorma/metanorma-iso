# frozen_string_literal: true

module Metanorma
  module Iso
    # ISO DOCX generation via Uniword.
    #
    # Architecture:
    #   metanorma-document model → Adapter → Uniword builders → DOCX/MHTML
    #
    # The Adapter orchestrates a team of renderer objects, each responsible
    # for one concern (cover page, boilerplate, sections, TOC, etc.).
    # Style resolution is delegated to StyleResolver; inline element
    # rendering to InlineRenderer.
    #
    # New document sections are added by extending the adapter's visit_root
    # flow. New element types are handled by extending visit_block.
    # New styles are added to style_mapping.yml (OCP).
    module Docx
      autoload :Adapter, "metanorma/iso/docx/adapter"
      autoload :AmendmentDoctype, "metanorma/iso/docx/amendment_doctype"
      autoload :BibDataText, "metanorma/iso/docx/bibdata_text"
      autoload :BoilerplateRenderer, "metanorma/iso/docx/boilerplate_renderer"
      autoload :BoxWrapper, "metanorma/iso/docx/box_wrapper"
      autoload :ColophonRenderer, "metanorma/iso/docx/colophon_renderer"
      autoload :CommentRenderer, "metanorma/iso/docx/comment_renderer"
      autoload :Context, "metanorma/iso/docx/context"
      autoload :Counter, "metanorma/iso/docx/context"
      autoload :Converter, "metanorma/iso/docx/converter"
      autoload :CorePropertiesBuilder, "metanorma/iso/docx/core_properties_builder"
      autoload :CoverRenderer, "metanorma/iso/docx/cover_renderer"
      autoload :CustomXmlItems, "metanorma/iso/docx/custom_xml_items"
      autoload :DocumentProperties, "metanorma/iso/docx/document_properties"
      autoload :FormulaRenderer, "metanorma/iso/docx/formula_renderer"
      autoload :HeaderFooterRenderer, "metanorma/iso/docx/header_footer_renderer"
      autoload :Importer, "metanorma/iso/docx/importer"
      autoload :IndexsectRenderer, "metanorma/iso/docx/indexsect_renderer"
      autoload :InlineRenderers, "metanorma/iso/docx/inline_renderers"
      autoload :InlineRenderer, "metanorma/iso/docx/inline"
      autoload :MathConversion, "metanorma/iso/docx/math_conversion"
      autoload :MiddleTitleRenderer, "metanorma/iso/docx/middle_title_renderer"
      autoload :ModelUtils, "metanorma/iso/docx/model_utils"
      autoload :PageScheme, "metanorma/iso/docx/page_scheme"
      autoload :PreParsePruner, "metanorma/iso/docx/pre_parse_pruner"
      autoload :PrefaceRenderer, "metanorma/iso/docx/preface_renderer"
      autoload :Renderers, "metanorma/iso/docx/renderers"
      autoload :SectionManager, "metanorma/iso/docx/section_manager"
      autoload :SourcecodeRenderer, "metanorma/iso/docx/sourcecode_renderer"
      autoload :StyleResolver, "metanorma/iso/docx/style_resolver"
      autoload :StyleLibrary, "metanorma/iso/docx/style_library"
      autoload :StyleMapping, "metanorma/iso/docx/style_mapping"
      autoload :StyleMappingValidator, "metanorma/iso/docx/style_mapping_validator"
      autoload :Templates, "metanorma/iso/docx/style_mapping"
      autoload :TemplateExtractor, "metanorma/iso/docx/template_extractor"
      autoload :TemplateProvenance, "metanorma/iso/docx/template_provenance"
      autoload :UnknownStyleError, "metanorma/iso/docx/errors"
      autoload :NumberingLibrary, "metanorma/iso/docx/errors"
      autoload :TocBuilder, "metanorma/iso/docx/toc_builder"

      # Default template path (DIS) for backward compatibility.
      def self.default_docx_template
        Templates.template_path(:dis)
      end
    end
  end
end
