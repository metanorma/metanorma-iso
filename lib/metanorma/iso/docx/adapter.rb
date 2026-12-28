# frozen_string_literal: true

require "uniword"
require "metanorma/document"
require "moxml"
# Resolves to the canonical copy in lib/metanorma/iso/document.rb (this gem's
# lib precedes metanorma-document's lib in $LOAD_PATH).
require "metanorma/iso/document"

module Metanorma
  module Iso
    module Docx
      # Converts a Metanorma::Iso::Document::Root model to DOCX/MHTML via Uniword.
      #
      # Architecture:
      #   metanorma-document model → Adapter → Uniword builders → DOCX/MHTML
      #
      # The Adapter delegates to specialized renderer objects:
      #   - CoverRenderer      — cover page from bibdata
      #   - BoilerplateRenderer — copyright, license, address
      #   - SectionManager     — section breaks, headers, footers
      #   - TocBuilder         — table of contents entries
      #   - InlineRenderer     — inline element rendering
      #
      # Dispatch is class-keyed via Renderers::Registry (single source of
      # truth). Each content type maps to exactly one Renderer (MECE).
      # Adding a new type = adding one +#register+ call in
      # +#build_registry+ — no edit to existing dispatch logic (OCP).
      #
      # Output format is determined by file extension (.docx or .doc).
      class Adapter
        NUMBER_MATH_WRAPPERS = %w[mstyle mrow].freeze
        # Text forms a stem may carry next to its MathML.
        NUMBER_STEM_COPIES = %w[asciimath latexmath].freeze
        EXAMPLE_BLOCKS = %w[
          p list ul ol dl table note example sourcecode figure formula quote
          requirement recommendation permission admonition fmt-source
        ].freeze
        EXAMPLE_LABELS = %w[name fmt-name fmt-xref-label].freeze

        include ModelUtils

        attr_reader :context, :resolver

        # (model_class, renderer_class) pairs for renderers that share the
        # standard (resolver, context, inline_renderer, walker) constructor.
        # Adding a new block renderer = one line in this table.
        BLOCK_RENDERERS = [
          [Metanorma::Document::Components::MultiParagraph::AdmonitionBlock,
           Renderers::AdmonitionRenderer],
          [Metanorma::Document::Components::MultiParagraph::QuoteBlock,
           Renderers::QuoteRenderer],
          [Metanorma::Document::Components::AncillaryBlocks::ExampleBlock,
           Renderers::ExampleRenderer],
          [Metanorma::Document::Components::Blocks::NoteBlock,
           Renderers::NoteRenderer],
          [Metanorma::Document::Components::Paragraphs::ParagraphBlock,
           Renderers::ParagraphRenderer],
          [Metanorma::Document::Components::Lists::OrderedList,
           Renderers::OrderedListRenderer],
          [Metanorma::Document::Components::Lists::UnorderedList,
           Renderers::UnorderedListRenderer],
          [Metanorma::Document::Components::Tables::TableBlock,
           Renderers::TableRenderer],
        ].freeze

        SECTION_RENDERERS = [
          [Metanorma::Iso::Document::Sections::IsoAnnexSection,
           Renderers::AnnexRenderer],
          [Metanorma::Iso::Document::Sections::IsoTermsSection,
           Renderers::TermsSectionRenderer],
          [Metanorma::Iso::Document::Sections::IsoClauseSection,
           Renderers::ClauseRenderer],
          [Metanorma::Standoc::Document::Sections::DefinitionSection,
           Renderers::DefinitionSectionRenderer],
          [Metanorma::Standoc::Document::Sections::StandardReferencesSection,
           Renderers::ReferencesRenderer],
          [Metanorma::Document::Components::Sections::ReferencesSection,
           Renderers::ReferencesRenderer],
          [Metanorma::Iso::Document::Terms::IsoTerm,
           Renderers::TermRenderer],
          [Metanorma::Document::Components::BibData::BibliographicItem,
           Renderers::BibliographyRenderer],
          [Metanorma::Standoc::Document::Blocks::AmendBlock,
           Renderers::AmendRenderer],
          [Metanorma::Iso::Document::Blocks::AmendPresentation,
           Renderers::AmendRenderer],
        ].freeze

        # (model_class, renderer_class) pairs for renderers with a no-arg
        # constructor (no resolver/context/walker wiring needed).
        SPECIAL_RENDERERS = [
          [Metanorma::Document::Components::EmptyElements::PageBreakElement,
           Renderers::PageBreakRenderer],
          [Metanorma::Document::Components::EmptyElements::HorizontalRuleElement,
           Renderers::HorizontalRuleRenderer],
          [Metanorma::Document::Components::IdElements::Bookmark,
           Renderers::NullRenderer],
        ].freeze

        # Output extensions routed through the MHTML save path.
        MHTML_EXTENSIONS = [".doc", ".mht", ".mhtml"].freeze

        # @param template [Symbol] :dis or :simple (default :dis)
        # @param template_path [String, nil] explicit template DOCX path
        # @param style_mapping_config [String, nil] explicit YAML config path
        def initialize(template: :dis, template_path: nil,
                       style_mapping_config: nil)
          @template = template
          @template_path = template_path ||
            Metanorma::Iso::Docx::Templates.template_path(template)
          @style_mapping = StyleMapping.new(
            template: template, config_path: style_mapping_config,
          )
          @context = Context.new
          @resolver = StyleResolver.new(@style_mapping, @context)
        end

        # Convert an XML string or file path to DOCX (.docx) or MHTML (.doc).
        def convert(xml_input, output_path)
          convert_model(parse_xml(xml_input), output_path)
        end

        # Core interleaves the member roots with HTML section breaks. The
        # adapter inserts native Word page breaks between the same members.
        def convert_collection(wrapper, fragments, output_path)
          body = Nokogiri::XML("<body>#{fragments}</body>") { |cfg| cfg.strict.huge.nonet }
          roots = %w[metanorma iso-standard]
          members = body.root.element_children.select { |node| roots.include?(node.name) }
          raise ArgumentError, "No ISO collection members" if members.empty?

          convert_model(parse_xml(wrapper), output_path, members: members)
        end

        # Convert an already-parsed model to DOCX or MHTML.
        def convert_model(model, output_path, members: nil)
          doc = create_document
          reset_state(doc)
          @collection_members = members
          visit_root(model, doc)
          apply_custom_properties(model, doc)
          apply_core_properties(model, doc)
          apply_custom_xml(doc) unless mhtml_output?(output_path)
          save_document(doc.model, output_path)
        end

        private

        def reset_state(doc)
          build_core_state(doc)
          build_top_level_renderers
          build_internal_renderers
          build_registry
          build_zone_renderers
          wire_comment_lookup
        end

        def build_core_state(doc)
          @context = Context.new
          @context.amendment_source_numbers = amendment_source_numbers?
          @resolver = StyleResolver.new(@style_mapping, @context)
          @inline_renderer = InlineRenderer.new(@context, @resolver, doc)
        end

        def build_top_level_renderers
          @cover_renderer = CoverRenderer.new(@resolver, @context)
          @boilerplate_renderer =
            BoilerplateRenderer.new(@resolver, @inline_renderer) do |block, doc|
              dispatch(block, doc)
            end
          @header_footer_renderer = HeaderFooterRenderer.new(@resolver)
          @section_manager =
            SectionManager.new(@resolver, @header_footer_renderer)
          @toc_builder = TocBuilder.new(@resolver, @inline_renderer, @context)
          @comment_renderer =
            CommentRenderer.new(@resolver, @inline_renderer)
        end

        def build_internal_renderers
          @walker = Renderers::Walker.new(->(node, d) { dispatch(node, d) })
          @formula_renderer = FormulaRenderer.new(@resolver, @inline_renderer,
                                                  context: @context,
                                                  walker: @walker)
          @sourcecode_renderer =
            SourcecodeRenderer.new(@resolver, @inline_renderer)
          @definition_list_renderer =
            new_renderer(Renderers::DefinitionListRenderer)
          @image_renderer = new_renderer(Renderers::ImageRenderer)
        end

        def build_zone_renderers
          @middle_title_renderer = MiddleTitleRenderer.new(
            resolver: @resolver, inline_renderer: @inline_renderer,
            color: @template == :dis ? MiddleTitleRenderer::DIS_COLOR : nil,
          )
          @preface_renderer = new_renderer(PrefaceRenderer)
          @indexsect_renderer = IndexsectRenderer.new(
            resolver: @resolver, inline_renderer: @inline_renderer,
            walker: @walker
          )
          @colophon_renderer = ColophonRenderer.new(walker: @walker)
        end

        def wire_comment_lookup
          @inline_renderer.comment_id_lookup = method(:lookup_comment_id)
        end

        # Build the Registry of per-content-type renderers. Every content
        # type that the Adapter needs to dispatch is registered here;
        # +#dispatch+ only walks mixed content as a final fallback.
        def build_registry
          @registry = Renderers::Registry.new do |registry|
            register_block_renderers(registry)
            register_section_renderers(registry)
            register_special_renderers(registry)
          end
        end

        def register_block_renderers(registry)
          BLOCK_RENDERERS.each do |model, renderer|
            registry.register(model, new_renderer(renderer))
          end
          register_cached_block_renderers(registry)
        end

        def register_cached_block_renderers(registry)
          register_definition_list(registry)
          register_figure(registry)
          register_image(registry)
          register_sourcecode(registry)
          register_formula(registry)
        end

        def register_definition_list(registry)
          registry.register(
            Metanorma::Document::Components::Lists::DefinitionList,
            @definition_list_renderer,
          )
        end

        def register_figure(registry)
          registry.register(
            Metanorma::Document::Components::AncillaryBlocks::FigureBlock,
            new_renderer(Renderers::FigureRenderer,
                         image_renderer: @image_renderer.method(:call)),
          )
        end

        def register_image(registry)
          registry.register(
            Metanorma::Document::Components::IdElements::Image,
            @image_renderer,
          )
        end

        def register_sourcecode(registry)
          registry.register(
            Metanorma::Document::Components::AncillaryBlocks::SourcecodeBlock,
            @sourcecode_renderer,
          )
        end

        def register_formula(registry)
          registry.register(
            Metanorma::Document::Components::AncillaryBlocks::FormulaBlock,
            @formula_renderer,
          )
        end

        def register_section_renderers(registry)
          SECTION_RENDERERS.each do |model, renderer|
            registry.register(model, new_renderer(renderer))
          end
        end

        def register_special_renderers(registry)
          SPECIAL_RENDERERS.each do |model, renderer|
            registry.register(model, renderer.new)
          end
        end

        def new_renderer(klass, **extras)
          klass.new(
            resolver: @resolver,
            context: @context,
            inline_renderer: @inline_renderer,
            walker: @walker,
            **extras,
          )
        end

        def lookup_comment_id(annotation_target_id)
          @comment_renderer.lookup_comment_id(annotation_target_id)
        end

        def save_document(model, output_path)
          if mhtml_output?(output_path)
            save_mhtml(model, output_path)
          else
            Uniword::DocumentWriter.new(model).save(output_path)
          end
        rescue StandardError => e
          warn "[metanorma-iso] DOCX save failed: #{e.message}"
          raise
        end

        # Uniword's DocumentWriter MHTML route converts a bare DocumentRoot
        # without its relationships part, so every external hyperlink loses
        # its URL resolution and is dropped whole from the MHTML output —
        # the cover contact block's email/website lines came out empty.
        # Route MHTML saves through OoxmlToMhtmlConverter's relationships
        # parameter instead, preserving the hyperlink relationships that
        # the DOCX path keeps.
        def save_mhtml(model, output_path)
          mhtml_doc = Uniword::Transformation::OoxmlToMhtmlConverter
            .document_to_mht(model, model.core_properties,
                             with_footnote_relationships(model,
                                                         merged_document_relationships(model)))
          Uniword::Infrastructure::MimePackager
            .from_document(mhtml_doc).package(output_path)
        end

        # The relationships part for MHTML rendering: the loaded template
        # rels plus the rels the IdAllocator registered during rendering.
        # Builder-added relationships (hyperlinks, images) are merged into
        # the saved rels part only by the DOCX reconciler, so on the MHTML
        # path the merge happens here (same target-dedup rule as
        # Docx::Reconciler::PackageStructure#append_allocator_rels).
        def merged_document_relationships(model)
          allocated = Array(model.allocator&.all_rels(scope: :document))
          return model.document_rels if allocated.empty?

          base = model.document_rels
          rels = Array(base&.relationships).map do |rel|
            Uniword::Ooxml::Relationships::PackageRelationship.new(
              id: rel.id,
              type: rel.type,
              target: rel.target,
              target_mode: rel.target_mode,
            )
          end
          targets = rels.filter_map(&:target)
          allocated.reject { |e| targets.include?(e[:target]) }
            .each do |entry|
              rels << Uniword::Ooxml::Relationships::PackageRelationship.new(
                id: entry[:id],
                type: entry[:type],
                target: entry[:target],
                target_mode: entry[:target_mode],
              )
            end
          Uniword::Ooxml::Relationships::PackageRelationships.new(relationships: rels)
        end

        # MHTML resolves every hyperlink against one relationships part,
        # while DOCX keeps footnote links in word/_rels/footnotes.xml.rels,
        # whose ids restart at rId1. Give each footnote hyperlink a fresh id
        # that is unique across both parts and register its relationship.
        def with_footnote_relationships(model, rels)
          fn_rels = model.footnotes_rels&.relationships
          links = footnote_hyperlinks(model)
          return rels if Array(fn_rels).empty? || links.empty?

          merged = Array(rels&.relationships).dup
          links.each_with_index do |link, index|
            rel = Array(fn_rels).find { |r| r.id == link.id }
            next unless rel

            link.id = "rIdFn#{index + 1}"
            merged << Uniword::Ooxml::Relationships::PackageRelationship.new(
              id: link.id, type: rel.type, target: rel.target,
              target_mode: rel.target_mode
            )
          end
          Uniword::Ooxml::Relationships::PackageRelationships.new(relationships: merged)
        end

        def footnote_hyperlinks(model)
          entries = model.footnotes&.footnote_entries
          Array(entries).flat_map do |entry|
            Array(entry.paragraphs).flat_map { |p| Array(p.hyperlinks) }
          end.select(&:id)
        end

        def mhtml_output?(path)
          MHTML_EXTENSIONS.include?(File.extname(path).downcase)
        end

        def parse_xml(source)
          xml = case source
                when String
                  if File.exist?(source)
                    File.read(source,
                              encoding: "utf-8")
                  else
                    source
                  end
                else
                  source.to_s
                end
          parse_model_with_ordering(root_class, flatten_number_stems(xml))
        end

        # Whether an amendment's headings carry the numbers written in the
        # source ("2.", "Annex A"), with Word list numbering off. ISO
        # amendments leave headings unnumbered outside <newcontent>.
        def amendment_source_numbers?
          false
        end

        # Flavors that add sections to the ISO model override this.
        def root_class
          Metanorma::Iso::Document::Root
        end

        # TtElement models only text and semx, so bold, italic, links,
        # footnotes and stems inside <tt> would be dropped. A SemxElement
        # models them, so moving the content into one keeps it, and
        # MonospaceRenderer styles it as InlineCode.
        def wrap_rich_monospace(document)
          document.xpath("//*[local-name()='tt']" \
                         "[*[not(local-name()='semx')]]").each do |tt|
            semx = document.create_element("semx")
            semx.namespace = tt.namespace
            semx["element"] = "tt"
            semx.children = tt.children
            tt.children = semx
          end
        end

        # ExampleBlock does not map inline markup. Keep the caption on the
        # example and let the paragraph model read the mixed content in order.
        def wrap_inline_cell_examples(document)
          cells = "//*[local-name()='td' or local-name()='th']"
          document.xpath("#{cells}/*[local-name()='example']").each do |example|
            next if example.element_children.any? { |child| EXAMPLE_BLOCKS.include?(child.name) }

            body = example.children.reject { |child| EXAMPLE_LABELS.include?(child.name) }
            next unless body.any?(&:element?)

            paragraph = Nokogiri::XML::Node.new("p", document)
            paragraph.namespace = example.namespace
            body.each { |child| paragraph.add_child(child) }
            example.add_child(paragraph)
          end
        end

        # Numeric table cells need a Stem run, not a tree of MathML models.
        # Keep block formulas intact: their renderer emits OMML, not text.
        def flatten_number_stems(xml)
          document = Moxml.new.parse(xml, strict: false)
          # A failed parse answers a rootless document; leave the input alone.
          return xml if document.parse_errors.any? || document.root.nil?

          PreParsePruner.prune(document)
          prune_stem_twins(document)
          wrap_rich_monospace(document)
          wrap_inline_cell_examples(document)
          document.xpath("//*[local-name()='stem' or local-name()='fmt-stem']" \
                         "[not(ancestor::*[local-name()='formula'])]").each do |stem|
            container = number_stem_container(stem)
            number = container && number_stem_text(container)
            next unless number

            if container.name == "fmt-stem"
              container.content = number
            else
              # The stem renderer reads a semx's asciimath, not its text.
              text = document.create_element("asciimath")
              text.namespace = stem.namespace
              text.content = number
              container.children = text
            end
          end
          document.to_xml
        end

        # Collapses each semantic <stem> / <fmt-stem> twin pair (the
        # fmt-stem's semx source is the stem's id, both on one parent)
        # so the model parse reads the MathML once instead of twice.
        #
        # Most parents model <fmt-stem>, and the renderer already skips
        # the semantic twin there (fmt_twin_of_stem?), so the stem is
        # dropped. A <semx> parent (a table name, for example) does not
        # model <fmt-stem>: the parse discards the twin and the stem is
        # the only copy rendered, so there the stem is kept and takes the
        # fmt-stem's content, the formatted value, and the fmt-stem is dropped.
        def prune_stem_twins(document)
          document.xpath("//*[local-name()='fmt-stem']").each do |fmt|
            parent = fmt.parent
            next unless parent&.element?

            twin = fmt.at_xpath("./*[local-name()='semx']")
            stem = twin && parent.element_children.find do |child|
              child.name == "stem" && child["id"] == twin["source"]
            end
            next unless stem && prunable_in?(parent, twin)

            if parent.name == "semx"
              adopt_fmt_content(stem, fmt, twin)
            else
              stem.unlink
            end
          end
        end

        # A formula falls back to its semantic stem when the fmt-stem
        # carries no MathML (FormulaRenderer#extract_mathml): keep it then.
        def prunable_in?(parent, twin)
          parent.name != "formula" ||
            !twin.at_xpath(".//*[local-name()='math']").nil?
        end

        # The kept stem carries the presentation rendering (ISO decimal
        # comma, digit grouping); its own MathML holds the raw number.
        def adopt_fmt_content(stem, fmt, twin)
          stem.children = twin.children
          fmt.unlink
          sync_number_copies(stem)
        end

        # A number-only stem is rendered from its asciimath copy, which still
        # holds the raw number; make it match the formatted MathML.
        def sync_number_copies(stem)
          maths = stem.element_children.select { |child| child.name == "math" }
          number = maths.one? && !loose_text?(stem) &&
            math_number_text(maths.first)
          return unless number

          stem.element_children.each do |child|
            child.content = number if NUMBER_STEM_COPIES.include?(child.name)
          end
        end

        # fmt-stem wraps its MathML in a semx that points back to the
        # semantic stem; flatten inside the semx so that link survives.
        def number_stem_container(stem)
          return stem unless stem.name == "fmt-stem"

          children = stem.element_children
          return stem unless children.one? && children.first.name == "semx"
          return if loose_text?(stem)

          children.first
        end

        # One number-only <math>, plus optional asciimath/latexmath copies
        # that hold the same number (the text the renderer prefers).
        def number_stem_text(container)
          return if loose_text?(container)

          maths, copies = container.element_children
            .partition { |child| child.name == "math" }
          return unless maths.one? &&
            copies.all? { |child| NUMBER_STEM_COPIES.include?(child.name) }

          number = math_number_text(maths.first)
          number if number && copies.all? { |child| child.text.strip == number }
        end

        def math_number_text(math)
          node = math
          while node.name == "math" || NUMBER_MATH_WRAPPERS.include?(node.name)
            return unless node.element_children.one?
            return if styled_wrapper?(node) || loose_text?(node)

            node = node.element_children.first
          end
          return unless node.name == "mn" &&
            node.namespace&.href == "http://www.w3.org/1998/Math/MathML"
          return unless node.children.one? && node.children.first.text?

          value = node.text
          value if NUMBER_PATTERN.match?(value)
        end

        def loose_text?(node)
          node.children.any? { |child| child.text? && !child.text.strip.empty? }
        end

        # mathcolor, scriptlevel etc. change rendering; only displaystyle is
        # invisible to the text path.
        def styled_wrapper?(node)
          %w[mstyle mrow].include?(node.name) &&
            node.attribute_nodes.any? { |attr| attr.name != "displaystyle" }
        end

        def create_document
          if @template_path && File.exist?(@template_path)
            @template_root ||= Uniword.load(@template_path)
            root = @template_root
            @template_margins ||= SectionManager.template_margins(root)
            @template_references ||= SectionManager.template_references(root)
            if root.body
              root.body.paragraphs.clear
              root.body.tables.clear
              root.body.structured_document_tags.clear
              root.body.bookmark_starts.clear
              root.body.bookmark_ends.clear
              root.body.element_order = [] if root.body.element_order
              root.body.section_properties = nil
            end
            reset_footnotes_rels(root)
            clear_user_footnotes(root)
            clear_user_endnotes(root)
            root.custom_properties = nil
            root.custom_xml_items = nil
            # The template has no comments; drop the previous conversion's.
            root.comments = nil
            clear_custom_xml_references(root)
            clear_stale_template_content(root)
            setup_allocator(root)
            Uniword::Builder::DocumentBuilder.new(root,
                                                  allocator: root.allocator)
          else
            Uniword::Builder::DocumentBuilder.new
          end
        end

        # Create and seed an IdAllocator on the root so that hyperlink,
        # image, and other relationship-bearing elements get proper rId
        # references instead of raw URLs. The allocator is seeded from the
        # template's existing relationships to avoid rId collisions.
        def setup_allocator(root)
          return if root.allocator

          allocator = Uniword::Docx::IdAllocator.new
          if root.document_rels&.relationships
            allocator.seed_from_rels(root.document_rels.relationships)
          end
          root.allocator = allocator
        end

        # The loaded template is reused across conversions, so the footnotes
        # relationships (which footnote hyperlinks add to) restart from the
        # template's own on every conversion.
        def reset_footnotes_rels(root)
          @template_footnotes_rels ||= Array(root.footnotes_rels&.relationships).dup
          root.footnotes_rels = if @template_footnotes_rels.empty?
                                  nil
                                else
                                  Uniword::Ooxml::Relationships::PackageRelationships.new(
                                    relationships: @template_footnotes_rels.dup,
                                  )
                                end
        end

        def clear_user_footnotes(root)
          return unless root.footnotes

          root.footnotes.footnote_entries.reject! do |e|
            e.type != "separator" && e.type != "continuationSeparator"
          end
          root.footnotes.element_order = [] if root.footnotes.element_order
        end

        def clear_user_endnotes(root)
          return unless root.endnotes

          root.endnotes.endnote_entries.reject! do |e|
            e.type != "separator" && e.type != "continuationSeparator"
          end
          root.endnotes.element_order = [] if root.endnotes.element_order
        end

        def clear_custom_xml_references(root)
          root.content_types&.overrides&.reject! do |o|
            o.part_name.to_s == "/docProps/custom.xml" ||
              o.part_name.to_s.include?("customXml/")
          end
          remove_relationships_by_type(root.package_rels, "custom-properties")
          remove_relationships_by_type(root.document_rels, "/customXml")
        end

        def clear_stale_template_content(root)
          root.image_parts = nil
          variables = root.settings&.doc_vars&.doc_var
          variables&.reject! do |variable|
            variable.name.to_s.start_with?("TPS_Field_ISO ")
          end
          remove_relationships_by_type(root.document_rels, "/image")
          remove_relationships_by_type(root.document_rels, "/customXml")
        end

        def remove_relationships_by_type(rels, type_fragment)
          return unless rels&.relationships

          rels.relationships.reject! do |rel|
            rel.type.to_s.include?(type_fragment)
          end
        end

        def apply_custom_properties(model, doc)
          props = DocumentProperties.new(model).build
          doc.model.custom_properties = props if props
        end

        def apply_core_properties(model, doc)
          doc.model.core_properties = CorePropertiesBuilder.new(model).build
        end

        def apply_custom_xml(doc)
          CustomXmlItems.new.apply(doc.model)
        end

        # ── Root-level visitors ────────────────────────────────────────
        #
        # The document has three sections with different page numbering:
        #   1. Cover page (no numbering)
        #   2. Front matter (roman numerals: TOC, Foreword, Introduction)
        #   3. Body (arabic starting at 1: Scope through Bibliography)
        #
        # Layout:
        #   Cover page content (from bibdata)
        #   Warning/license (from boilerplate)
        #   [SECTPR — end of cover section]
        #   Copyright page (from boilerplate)
        #   [PAGE BREAK]
        #   TOC heading + entries
        #   [PAGE BREAK]
        #   Foreword
        #   [PAGE BREAK]
        #   Introduction
        #   [SECTPR — end of front matter, roman numerals]
        #   Middle title (MainTitle1/MainTitle2)
        #   Body sections (Scope, Terms, etc.)
        #   Annexes (each starts with PAGE BREAK)
        #   Bibliography
        #   Colophon
        #   Index
        #   [SECTPR — body section, arabic page numbers]

        def start_front_matter(doc, running_text)
          @section_manager.template_margins = @template_margins || {}
          @section_manager.template_references = @template_references || {}
          @section_manager.cover_text = running_text
          @section_manager.insert_cover_section(doc)
          @context.text_width = @section_manager.text_width(:front)
        end

        # Flavors override this with the same two arguments, so collection
        # members travel in @collection_members.
        def visit_root(model, doc)
          members = @collection_members
          @context.in_amendment = AmendmentDoctype.amendment?(model)

          # ── Render annotations (comments) before body traversal ──
          @comment_renderer.render(model.annotation_container, doc) unless members

          # ── Section 1: Cover page ──
          @cover_renderer.render(model.bibdata, doc)
          @boilerplate_renderer.render_license(model.boilerplate, doc)
          bib_text = BibDataText.new(model)
          running_text = { header_text: bib_text.header, copyright_text: bib_text.copyright }
          start_front_matter(doc, running_text)

          # ── Copyright page (still cover section's next page) ──
          @boilerplate_renderer.render_copyright(model.boilerplate, doc)
          doc.page_break

          # ── Section 2: Front matter (roman numerals) ──
          # Amendments carry no table of contents.
          unless @context.in_amendment
            @toc_builder.render(model, doc)
            doc.page_break
          end

          @preface_renderer.render(model.preface, doc) if model.preface

          @section_manager.insert_front_matter_section(doc, **running_text)

          # ── Section 3: Body (arabic page numbers) ──
          # The reference DOCX layout places the document title on a
          # separate page between front matter and body, using the
          # MainTitle1 (intro+main) and MainTitle2 (title-part) paragraph
          # styles. Delegated to MiddleTitleRenderer.
          @context.text_width = @section_manager.text_width(:body)
          @middle_title_renderer.render(model, doc)
          if members
            members.each_with_index do |member, index|
              doc.page_break unless index.zero?
              visit_member(parse_xml(member.to_xml), doc)
            end
          elsif model.sections
            visit_sections(model.sections, doc)
          end
          visit_back_matter(model, doc)
          @section_manager.apply_body_section(doc, **running_text)
          lines = bib_text.colophon
          @section_manager.apply_colophon_section(doc, running_text[:copyright_text], **lines) if lines
        end

        def visit_member(model, doc)
          @context.in_amendment = AmendmentDoctype.amendment?(model)
          @comment_renderer.render(model.annotation_container, doc)
          @middle_title_renderer.render(model, doc)
          @preface_renderer.render(model.preface, doc) if model.preface
          visit_sections(model.sections, doc) if model.sections
          visit_back_matter(model, doc)
        end

        def visit_back_matter(model, doc)
          model.annex&.each { |a| dispatch(a, doc) }
          visit_bibliography(model.bibliography, doc) if model.bibliography
          @colophon_renderer.render(model.colophon, doc) if model.colophon
          @indexsect_renderer.render(model.indexsect, doc) if model.indexsect
        end

        def visit_sections(sections, doc)
          render_in_display_order(sections, doc)
        end

        # Walk sections children in +displayorder+ attribute order rather
        # than raw XML order. The presentation XML places <references>
        # at the end of <sections> regardless of its displayorder value,
        # so the walker must reorder to keep "Normative references"
        # between "Scope" and "Terms and definitions".
        def render_in_display_order(sections, doc)
          children = []
          each_ordered_element(sections) do |type, obj|
            next if type == :text

            children << obj
          end
          children.sort_by { |child| display_order_of(child) }.each do |child|
            dispatch(child, doc)
          end
        end

        def display_order_of(node)
          return 999_999 unless node.is_a?(Lutaml::Model::Serializable)
          return 999_999 unless node.class.attributes.key?(:displayorder)

          node.displayorder || 999_999
        end

        def visit_bibliography(bib, doc)
          @context.with_bibliography do
            bib.references&.each { |r| visit_references_section(r, doc) }
            bib.clause&.each { |c| dispatch(c, doc) }
          end
        end

        # ── Middle title page ────────────────────────────────────────
        #
        # The reference DOCX renders the document title on a separate
        # page between front matter and body. Era C uses MainTitle1 for
        # the intro+main combination and MainTitle2 for the part title.
        # Delegated to MiddleTitleRenderer.

        # ── Section visitors ───────────────────────────────────────────

        def visit_references_section(refs_sect, doc)
          title = refs_sect.fmt_title || refs_sect.title
          if title
            para = Uniword::Builder::ParagraphBuilder.new
            para.style = @resolver.paragraph_style(:bibliography)
            renderer = @registry.lookup(refs_sect.class)
            renderer.with_bookmark(refs_sect, para) do
              @inline_renderer.render_heading(title, para)
            end
            doc << para
          end

          is_normative = refs_sect.normative.to_s == "true"
          @context.with_normative(is_normative) do
            walk_mixed_content(refs_sect, doc)
            render_section_admonitions(refs_sect, doc)
          end
        end

        # Admonition children of the references section (e.g. an `[EDITOR]`
        # editorial note following the reference list) render after the
        # walked content — 1.17.0 carried them ("EDITORIAL NOTE — …").
        # The section model is unordered, so the fallback walk cannot place
        # them by document order; they are dispatched explicitly here once
        # the model carries them (StandardReferencesSection admonition
        # mapping, metanorma-iso#1764).
        def render_section_admonitions(refs_sect, doc)
          return unless refs_sect.class.attributes.key?(:admonition)

          Array(refs_sect.admonition).each { |admonition| dispatch(admonition, doc) }
        end

        # ── Block visitors (central dispatch) ──────────────────────────
        #
        # Class-keyed dispatch via the Renderers::Registry. Each content
        # type maps to exactly one Renderer instance (MECE). The Registry
        # walks the ancestor chain so subclasses (e.g., IsoClauseSection
        # which inherits from ParagraphBlock) hit the registered renderer
        # for their nearest registered ancestor.
        #
        # Inheritance example: an IsoClauseSection dispatches to its own
        # ClauseRenderer via its explicit entry; subclasses with their
        # own entries always win (exact-class match first).

        # Dispatch entry point used by Renderers::Walker.
        def dispatch(node, doc)
          renderer = @registry.lookup(node.class)
          return walk_mixed_content(node, doc) unless renderer
          return renderer.render(node, doc) unless ANCHORED_BLOCKS
                                                   .any? { |k| node.is_a?(k) }

          render_anchored(renderer, node, doc)
        end

        # Blocks whose renderers emit plain paragraphs without a bookmark
        # of their own: the block's id/anchor lands on the first paragraph
        # it produces, so the id stays a valid anchor target.
        ANCHORED_BLOCKS = [
          Metanorma::Document::Components::MultiParagraph::AdmonitionBlock,
          Metanorma::Document::Components::MultiParagraph::QuoteBlock,
          Metanorma::Document::Components::AncillaryBlocks::ExampleBlock,
          Metanorma::Document::Components::AncillaryBlocks::SourcecodeBlock,
          Metanorma::Document::Components::Blocks::NoteBlock,
          Metanorma::Document::Components::Lists::OrderedList,
          Metanorma::Document::Components::Lists::UnorderedList,
          Metanorma::Document::Components::Lists::DefinitionList,
        ].freeze

        def render_anchored(renderer, node, doc)
          result = nil
          first = Renderers::Anchoring.first_paragraph_added(doc) do
            result = renderer.render(node, doc)
          end
          Renderers::Anchoring.anchor(@context, node, first) if first
          result
        end

        # ── Tree walking ───────────────────────────────────────────────
        #
        # Delegates to Renderers::Walker so traversal logic lives in one
        # place. Adapter methods (visit_bibliography, visit_references_section,
        # etc.) call this to recurse into children; the walker dispatches
        # each child back through +#dispatch+.

        def walk_mixed_content(node, doc)
          @walker.walk(node, doc)
        end
      end
    end
  end
end
