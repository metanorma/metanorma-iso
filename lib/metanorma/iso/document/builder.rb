# frozen_string_literal: true

require "relaton/iso"
require "liquid"

# The ISO i18n label pack (i18n-<tag>.yaml) layers over the core packs for
# document labels (references titles, terms boilerplate, ...).
Metanorma::Document::Builder::Labels.register_pack_dir(
  File.expand_path("../i18n", __dir__),
)

module Metanorma
  module Iso
    module Document
      # The ISO document builder: the ISO sections vocabulary (preface,
      # foreword, introduction, scope, normative references, terms and
      # definitions, symbols, annexes) and the ISO bibliographic record as a
      # Relaton ISO item.
      class Builder < ::Metanorma::Document::Builder
        ISO = ::Metanorma::Iso::Document

        # The term macros that designate a term (the paragraph holding the
        # macro becomes a designation of the term entry).
        DESIGNATION_MACROS = {
          "preferred" => "preferred", "alt" => "admitted",
          "admitted" => "admitted", "deprecated" => "deprecates",
          "domain" => "domain",
        }.freeze

        autoload :Bibdata, "#{__dir__}/builder/bibdata"
        autoload :Terminology, "#{__dir__}/builder/terminology"

        def build(document)
          @embedded_headers = []
          if document.is_a?(CORE::DocumentElement)
            @embedded_headers = resolve_embeds_in(document, embed_base_dir)
          end
          root = super
          add_embedded_relations(root)
          root
        end

        def build_body(root, body)
          root.preface ||= ISO::Sections::IsoPreface.new
          root.preface.foreword ||= []
          root.sections.clause ||= []
          root.annex ||= []
          root.bibliography ||= ::Metanorma::Standoc::Document::Sections::BibliographySection.new
          root.bibliography.references ||= []

          # Resolve the bibliography entries before the body is built, so a
          # term source can read the cited item's identifier, and number the
          # bibliography in its sorted order before citations render their
          # citeas identifiers. The records are prefetched concurrently
          # before the entries are resolved.
          @eref_status_noted = {}
          @bibliography_orders = {}.compare_by_identity
          withdrawn_note(root.bibdata, add_id: false)
          prefetch_bibliography(body)
          presort_bibliography(body)

          leading = preamble_blocks(body)
          if preamble_content?(leading)
            add_foreword(root, leading)
          else
            # An annotation-only preamble has no foreword to carry it; the
            # annotations still relocate to the annotation container.
            leading.each_with_index do |node, index|
              reviewer_annotation(node, "document/reviewer/#{index}")
            end
          end

          # The parser hoists the document's bibliography nodes to the front
          # of the body; the references sections belong at their source
          # position (normative references before the bibliography), so the
          # hoisted bibliography nodes are built after the sections.
          preamble = {}.compare_by_identity
          leading.each { |node| preamble[node] = true }
          bibliographies = []
          @seen_section_headers = {}
          body.each_with_index do |node, index|
            next if preamble[node]

            case node
            when CORE::SectionElement
              add_iso_section(root, node)
            when CORE::Bibliography
              bibliographies << node
            when CORE::ReviewerBlock, CORE::SidebarBlock
              reviewer_annotation(node, "document/reviewer/#{index}")
            end
          end
          bibliographies.each do |node|
            add_references(root, node, normative: normative_references?(node))
          end
          add_boilerplate(root)
          root.bibliography = nil if empty_bibliography?(root.bibliography)
          root
        end

        # The legacy renderer emits <bibliography> only when the document
        # has references; an empty container is omitted.
        def empty_bibliography?(bibliography)
          bibliography.nil? ||
            (Array(bibliography.references).empty? &&
              Array(bibliography.clause).empty?)
        end

        # The preamble: the blocks before the first section of the body.
        # The document title, comments, front matter and a bibliography
        # block are not preamble content (the parser lists the bibliography
        # ahead of the sections).
        def preamble_blocks(body)
          leading = []
          body.each do |node|
            break if node.is_a?(CORE::SectionElement)

            next if comment?(node) || node.is_a?(CORE::Bibliography) ||
                    node.is_a?(CORE::FrontmatterBlock) ||
                    (node.is_a?(CORE::HeaderElement) && node.document_title?)

            leading << node
          end
          leading
        end

        # A preamble of review blocks only carries nothing the reader sees
        # (the annotations are relocated to the annotation container): no
        # foreword is emitted for it.
        def preamble_content?(leading)
          leading.any? do |node|
            !node.is_a?(CORE::ReviewerBlock) &&
              !node.is_a?(CORE::SidebarBlock)
          end
        end

        private

        def sections_class
          ISO::Sections::IsoSections
        end

        def clause_class
          ISO::Sections::IsoClauseSection
        end

        # The document's bibliographic record: the Relaton ISO item built
        # from the document attributes.
        def bibliography_data(_document)
          raise ArgumentError, "The ISO document model needs the flavor converter" unless @converter

          Bibdata.build(@node, converter: @converter)
        end

        # ---- document adoption (embed::) -------------------------------------

        # Splice each adopted document (its includes resolved, its own embeds
        # resolved first) after the top-level section carrying the directive,
        # matching the legacy embed preprocessor: the embedded header is not
        # spliced (it becomes the derivedFrom bibliographic relation).
        def resolve_embeds_in(document, base_dir)
          headers = []
          result = []
          Array(document.children).each do |child|
            embeds = []
            collect_embeds(child, embeds)
            if embeds.empty?
              result << child
              next
            end
            strip_embeds(child)
            result << child unless child.is_a?(CORE::Embed)
            embeds.each do |embed|
              adopted = adopt_embed(embed, base_dir)
              next unless adopted

              headers << adopted[:header]
              result.concat(adopted[:children])
            end
          end
          document.children = result
          headers
        end

        def collect_embeds(node, out)
          out << node if node.is_a?(CORE::Embed)
          return unless node.respond_to?(:children) &&
            node.class.attributes.key?(:children)

          Array(node.children).each { |child| collect_embeds(child, out) }
        end

        def strip_embeds(node)
          return unless node.respond_to?(:children) &&
            node.class.attributes.key?(:children)

          children = Array(node.children)
          filtered = children.reject { |child| child.is_a?(CORE::Embed) }
          node.children = filtered if filtered.size != children.size
          filtered.each { |child| strip_embeds(child) }
        end

        def adopt_embed(embed, base_dir)
          target = embed.target.to_s.strip
          return nil if target.empty?

          full = File.expand_path(target, base_dir)
          return nil unless File.file?(full)

          embedded_dir = File.dirname(full)
          core = ::Metanorma::Document::Builder::Source.parse(
            File.read(full), base_dir: embedded_dir,
            resolve_includes: true, docfile: full,
          )
          return nil unless core.is_a?(CORE::DocumentElement)

          attrs = embedded_header_attributes(core, full)
          child_headers = resolve_embeds_in(core, embedded_dir)
          header = { path: full, attrs: attrs, embeds: child_headers }
          children = Array(core.children).reject do |child|
            child.is_a?(CORE::HeaderElement) ||
              child.is_a?(CORE::CommentBlock) ||
              child.is_a?(CORE::CommentLine)
          end
          { header: header, children: children }
        end

        def embedded_header_attributes(core, full)
          attrs = ::Metanorma::Document::Builder::Attributes.from_document(
            core, filename: full, backend: embedded_header_backend(core),
          )
          header_title = Array(core.children).find do |child|
            child.is_a?(CORE::HeaderElement)
          end&.title
          attrs.set_attr("title", header_title.to_s) if header_title
          attrs
        end

        def embedded_header_backend(core)
          value = Array(core.attributes&.entries).find do |entry|
            entry.key.to_s == "mn-document-class"
          end&.value.to_s
          case value
          when "bsi" then :bsi
          when "en" then :en
          when "evs" then :evs
          else :iso
          end
        end

        def embed_base_dir
          dir = @node&.attr("docdir").to_s
          return dir unless dir.empty?

          docfile = @node&.attr("docfile").to_s
          docfile.empty? ? "" : File.dirname(File.expand_path(docfile))
        end

        # Each embedded document header becomes a derivedFrom relation, with
        # nested adoptions as nested derivedFrom relations, as the legacy
        # bibdata_embed_hdr_cleanup records.
        def add_embedded_relations(root)
          return if @embedded_headers.nil? || @embedded_headers.empty?
          return unless root.bibdata

          relations = @embedded_headers.filter_map do |header|
            embedded_header_relation(header)
          end
          return if relations.empty?

          root.bibdata.relation = Array(root.bibdata.relation) + relations
        end

        def embedded_header_relation(header)
          attrs = header[:attrs] or return nil

          ::Relaton::Bib::Relation.new(
            type: "derivedFrom",
            description: embedded_header_relation_description(attrs),
            bibitem: embedded_header_item(header, attrs),
          )
        end

        def embedded_header_item(header, attrs)
          item = Bibdata.build(attrs, converter: @converter)
          nested = Array(header[:embeds]).filter_map do |child|
            embedded_header_relation(child)
          end
          item.relation = Array(item.relation) + nested unless nested.empty?
          item
        end

        def embedded_header_relation_description(attrs)
          doctype = attrs.attr("doctype").to_s
          /european|regional/.match?(doctype) ? "regional standard" :
            "international standard"
        end

        def add_iso_section(root, node)
          type = duplicate_section_header?(node) ? nil : clause_type(node)
          style = attribute_value(node, "style")
          obligation = attribute_value(node, "obligation") ||
            current_section_obligation

          if appendix_section?(node) && node.level == 1
            add_annex(root, node, obligation)
          elsif type&.type == "foreword"
            with_foreword_anchor(authored_anchor(node)) do
              add_foreword(root, Array(node.children))
            end
          elsif type&.type == "introduction"
            add_introduction(root, node, obligation)
          elsif type&.type == "scope"
            append(root.sections, "clause",
                   build_clause(node, type: "scope", obligation: obligation))
          elsif type&.type == "normative-references"
            add_references(root, node, normative: true)
          elsif type&.type == "terms"
            add_terms(root, node)
          elsif type&.type == "definitions"
            append(root.sections, "definitions",
                   build_definitions_section(node, type.variant))
          elsif type&.type == "bibliography"
            add_references(root, node, normative: false)
          else
            append(root.sections, "clause", build_clause(node, obligation: obligation))
          end
        end

        def add_annex(root, node, obligation)
          annex = ISO::Sections::IsoAnnexSection.new
          section_identity(annex, node, obligation: obligation, inline_header: true)
          annex.title = title_element(node)
          with_section_obligation(obligation) do
            add_section_content(annex, node)
          end
          append(root, "annex", annex)
        end

        def add_introduction(root, node, obligation)
          introduction = ISO::Sections::IsoClauseSection.new
          section_identity(introduction, node, obligation: "informative")
          introduction.title = title_element(node)
          with_section_obligation("informative") do
            add_section_content(introduction, node)
          end
          root.preface.introduction = introduction
        end

        def with_foreword_anchor(anchor)
          previous = @foreword_anchor
          @foreword_anchor = anchor
          yield
        ensure
          @foreword_anchor = previous
        end

        def add_foreword(root, nodes)
          foreword = ISO::Sections::IsoForewordSection.new
          foreword.id = "_#{Metanorma::Utils.random_uuid}"
          foreword.anchor = @foreword_anchor unless @foreword_anchor.to_s.empty?
          foreword.obligation = "informative"
          foreword.title = foreword_title(
            preamble_title(nodes) || document_label("foreword") || "Foreword",
            nodes,
          )
          Array(nodes).each_with_index do |node, index|
            if node.is_a?(CORE::SectionElement)
              append(foreword, "clause", build_clause(node))
            else
              block(foreword, node, "document/foreword/#{index}")
            end
          end
          append(root.preface, "foreword", foreword)
        end

        # The foreword title, with the bookmarks of the review annotations
        # that open the preamble: the legacy review cleanup anchors them in
        # the generated foreword's <title> (its preceding sibling).
        def foreword_title(text, nodes)
          bookmarks = leading_review_bookmark_ids(nodes)
          return title_element(text) if bookmarks.empty?

          value = title_text(text)
          title = C::Inline::TitleWithAnnotationElement.new(
            id: "_#{Metanorma::Utils.random_uuid}",
          )
          bookmarks.each do |bookmark_id|
            append(title, "bookmark",
                   C::IdElements::Bookmark.new(id: bookmark_id,
                                               anchor: bookmark_id))
          end
          append(title, "#text", value) unless value.nil? || value.empty?
          title
        end

        def leading_review_bookmark_ids(nodes)
          Array(nodes).take_while do |node|
            node.is_a?(CORE::ReviewerBlock)
          end.filter_map do |node|
            id = node.attr("from").to_s
            id.empty? ? nil : id
          end
        end

        # The preamble's own title (its first block's `.Title`), when it
        # carries one.
        def preamble_title(nodes)
          first = Array(nodes).find { |node| !comment?(node) }
          title = first.respond_to?(:title) ? first.title.to_s.strip : ""
          title.empty? ? nil : title
        end

        # The ISO ol_cleanup drops an ordered list's type unless the
        # author declared the style.
        def ordered_list_default_type
          nil
        end

        # The ISO ol_cleanup drops the implicit arabic type a default `.`
        # marker would set; presentation enrichment assigns the depth-based
        # list type instead.
        def ordered_list_type_from_marker(_node)
          nil
        end

        # A bibliography-style section is the normative references section
        # when its declared clause type says so (the section title
        # classifies as normative-references).
        def normative_references?(node)
          clause_type(node)&.type == "normative-references"
        end

        def add_references(root, node, normative:)
          references = ::Metanorma::Standoc::Document::Sections::StandardReferencesSection.new
          section_identity(references, node, obligation: "informative")
          references.normative = normative
          references.references = []
          references.title = title_element(
            document_label(normative ? "normref" : "bibliography") || node
          )
          if node.is_a?(CORE::Bibliography)
            Array(node.entries).each do |entry|
              track_refid(entry.anchor_name)
              references.references << resolve_entry(entry)
            end
          else
            add_section_content(references, node)
          end
          add_normative_preface(references) if normative
          if !normative
            sorted = @bibliography_orders[node] ||
              sort_references(references.references)
            references.references = renumber_references(sorted)
          end
          renumber_reference_footnotes(references.references)
          cleanup_references_section(references)
          append(root.bibliography, "references", references)
        end

        # The legacy footnote cleanup numbers the document's footnotes in
        # document order, sharing a reference between footnotes with the
        # same content. The bibliography entries carry their footnotes as
        # markup on the Relaton title, so number those after the body has
        # been built, continuing its document footnote numbering.
        def renumber_reference_footnotes(references)
          seen = (@footnote_seen ||= {})[:document] ||= {}
          references.each do |item|
            Array(item.title).each do |title|
              content = title.content.to_s
              next unless content.include?("<fn")

              title.content = ::Metanorma::Document::Builder::Bibliography
                .renumber_markup_footnotes(content, seen)
            end
          end
          references
        end

        # The legacy bibliography renumbering: numeric citation labels
        # ("[n]", the metanorma docidentifier) are numbered in the sorted
        # bibliography's order.
        def renumber_references(references)
          references.each_with_index do |item, index|
            identifier = Array(item.docidentifier).find do |docid|
              docid.type == "metanorma" && /\A\[\d+\]\z/.match?(docid.content.to_s)
            end
            identifier.content = "[#{index + 1}]" if identifier
          end
          references
        end

        # The normative references preface: the boilerplate statement when
        # references exist, the "no normative references" statement when the
        # section is empty.
        def add_normative_preface(references)
          empty = references.references.empty? &&
            Array(references.subsections).empty?
          label = document_label(empty ? "norm_empty_pref" : "norm_with_refs_pref")
          return if label.nil? || label.empty?

          append(references, "p",
                 paragraph(CORE::ParagraphBlock.new(content: label),
                           "document/references/preface"))
        end

        def bibliography
          @bibliography ||= ::Metanorma::Document::Builder::Bibliography.new(
            @converter, @node, attachments: @extension_attachments,
          )
        end

        def prefetch_bibliography(nodes)
          entries = bibliography_entries(nodes)
          bibliography.prefetch(entries) unless entries.empty?
          entries.each { |entry| resolve_entry(entry) }
        end

        def bibliography_entries(nodes, out = [])
          Array(nodes).each do |node|
            case node
            when CORE::BibliographyEntry
              out << node
            when CORE::Bibliography
              out.concat(Array(node.entries))
            end
            next unless node.is_a?(CORE::DocumentElement) ||
                        node.is_a?(CORE::SectionElement) ||
                        node.is_a?(CORE::Block)

            bibliography_entries(node.children, out)
          end
          out
        end

        # The non-normative bibliography entries are sorted and numbered
        # before the body is built, so body citations render the final
        # citation labels.
        def presort_bibliography(nodes)
          bibliography_nodes(nodes).each do |node|
            next if normative_references?(node)

            items = Array(node.entries).map { |entry| resolve_entry(entry) }
            sorted = renumber_references(sort_references(items))
            @bibliography_orders[node] = sorted
          end
        end

        def bibliography_nodes(nodes, out = [])
          Array(nodes).each do |node|
            out << node if node.is_a?(CORE::Bibliography)
            next unless node.is_a?(CORE::DocumentElement) ||
                        node.is_a?(CORE::SectionElement) ||
                        node.is_a?(CORE::Block)

            bibliography_nodes(node.children, out)
          end
          out
        end

        def resolve_entry(entry)
          @resolved_entries ||= {}
          @resolved_entries[entry.anchor_name.to_s] ||= begin
            item = bibliography.resolve(entry)
            smartformat_item(item)
            status_notes(item)
            bibitems[entry.anchor_name.to_s] = item
            item
          end
        end

        # The legacy bibliography renderer applies the typography smart format
        # to the record's text nodes, including the nested records of its
        # relations.
        def smartformat_item(item)
          Array(item.title).each { |title| smartformat_field(title) }
          Array(item.abstract).each { |abstract| smartformat_field(abstract) }
          if item.docnumber.is_a?(String)
            formatted = smartformat_string(item.docnumber)
            item.docnumber = formatted unless formatted == item.docnumber
          end
          Array(item.relation).each do |relation|
            smartformat_item(relation.bibitem) if relation.bibitem
          end
          item
        end

        def smartformat_string(text)
          smartquotes? ? Metanorma::Utils.smartformat(text) : dumbquote_typography(text)
        end

        def smartformat_field(field)
          content = field.content
          return unless content.is_a?(String)

          formatted = if smartquotes?
                        Metanorma::Utils.smartformat(content)
                      else
                        dumbquote_typography(content)
                      end
          field.content = formatted unless formatted == content
        end

        # The legacy ISO bibliography cleanup annotates ISO/IEC reference
        # records that were withdrawn (or are drafts), as of the citing
        # document's publication date.
        def status_notes(item)
          unpublished_note(item)
          withdrawn_note(item)
        end

        def unpublished_status_note?(item)
          Array(item.note).any? do |note|
            note.type.to_s.split(",").map(&:strip).include?("Unpublished-Status")
          end
        end

        def unpublished_note(item)
          return if unpublished_status_note?(item)
          return if unpublished_reference?(item)

          # Drafts: see the legacy unpublished_note cleanup.
        end

        def unpublished_reference?(item)
          iso_iec_publisher?(item) or return true
          stage = item.status&.stage&.content.to_s
          !(stage.match?(/\d/) && stage.to_i < 60)
        end

        def withdrawn_note(item, add_id: true)
          Array(item.relation).each do |relation|
            withdrawn_note(relation.bibitem, add_id: add_id) if relation.bibitem
          end
          return if unpublished_status_note?(item)
          return unless withdrawn_reference?(item)

          message = replacement_standard(item)
          text = if message
                   document_label("cancelled_and_replaced").to_s.gsub("%") { message }
                 else
                   document_label("withdrawn").to_s
                 end
          id = add_id ? %( id="_#{Metanorma::Utils.random_uuid}") : ""
          item.note << ::Relaton::Bib::Note.new(
            type: "Unpublished-Status",
            content: %(<p#{id}>#{text}</p>),
          )
        end

        def withdrawn_reference?(item)
          return false unless iso_iec_publisher?(item)

          status = item.status
          status&.stage&.content.to_s.strip == "95" or return false
          status&.substage&.content.to_s.strip == "99" or return false
          withdrawal = withdrawal_date(item)
          cutoff = bibliography_cutoff
          !(cutoff && withdrawal && withdrawal > cutoff)
        end

        # The date the reference was superseded/withdrawn: the earliest
        # published date of an obsoletedBy or updates successor.
        def withdrawal_date(item)
          Array(item.relation)
            .select { |relation| %w(obsoletedBy updates).include?(relation.type) }
            .filter_map(&:bibitem)
            .flat_map { |bibitem| Array(bibitem.date) }
            .select { |date| %w(published circulated).include?(date.type) }
            .filter_map { |date| iso_date(date.at&.to_s) }
            .compact.min
        end

        def replacement_standard(item)
          relation = Array(item.relation).find { |r| r.type == "updates" }
          bibitem = relation&.bibitem or return nil
          content = bibitem.formattedref&.content
          if content.nil? || content.to_s.empty?
            identifier = Array(bibitem.docidentifier).find(&:primary) ||
              Array(bibitem.docidentifier).first
            content = identifier&.content
          end
          content = content.to_s
          content.empty? ? nil : content
        end

        def iso_iec_publisher?(item)
          Array(item.contributor).any? do |contributor|
            Array(contributor.role).any? { |role| role.type == "publisher" } &&
              iso_iec_organization?(contributor.organization)
          end
        end

        def iso_iec_organization?(organization)
          return false unless organization

          abbreviation = organization.abbreviation&.content.to_s
          return true if %w(ISO IEC).include?(abbreviation)

          names = Array(organization.name).map(&:content)
          names.any? do |name|
            ["International Organization for Standardization",
             "International Electrotechnical Commission"].include?(name)
          end
        end

        # The citing document's publication date: reference status annotations
        # are rewound to this date, so a reference does not show a status
        # change that only happened after the citing document was published.
        def bibliography_cutoff
          dates = Array(@root&.bibdata&.date)
            .select { |date| %w(published issued circulated).include?(date.type) }
            .filter_map { |date| iso_date(date.at&.to_s) }
          year = Array(@root&.bibdata&.copyright).first&.from
          dates << Date.new(year.to_i, 12, 31) if year.to_s.match?(/\A\d{4}\z/)
          dates.compact.max
        end

        # Complete a partial ISO date to the end of its period, so a status
        # change anywhere within the citing document's publication year still
        # counts as having occurred by publication.
        def iso_date(str)
          case str.to_s.strip
          when /\A(\d{4})\z/
            Date.new(Regexp.last_match(1).to_i, 12, 31)
          when /\A(\d{4})-(\d{2})/
            Date.new(Regexp.last_match(1).to_i, Regexp.last_match(2).to_i, -1)
          else
            begin
              Date.parse(str.to_s)
            rescue ArgumentError
              nil
            end
          end
        end

        # The bibliography is sorted by the declarative sort criteria
        # (Metanorma::Document::BibliographySort: flavor data plus
        # per-document overrides), over the model items — never a serialized
        # form.
        def sort_references(references)
          ::Metanorma::Document::BibliographySort
            .new(flavor: "iso", node: @node).sort(references)
        end

        # The prescribed terms section. A terms section holding nested terms
        # sections and no term entry of its own is the outer terms clause
        # (legacy `terms_terms_cleanup` renames <terms>[terms][not(term)]
        # to <clause type="terms">).
        def add_terms(root, node)
          register_term_designations(node)
          terms = build_terms(node)
          if Array(terms.terms).any? && Array(terms.term).empty?
            append(root.sections, "clause", terms_to_clause(terms))
          else
            append(root.sections, "terms", terms)
          end
        end

        def terms_to_clause(terms)
          clause = ISO::Sections::IsoClauseSection.new
          clause.clause = []
          clause.id = terms.id
          clause.obligation = terms.obligation
          clause.type = "terms"
          clause.title = terms.title
          clause.terms = Array(terms.terms) if terms.terms
          clause.definitions = Array(terms.definitions) if terms.definitions
          clause
        end

        def build_terms(node)
          add_term_sources(node)
          terms = ISO::Sections::IsoTermsSection.new
          section_identity(terms, node, obligation: "normative")
          terms.title = title_element(node)
          insert_terms_boilerplate_once(terms, node)
          Array(node.children).each_with_index do |child, index|
            if child.is_a?(CORE::SectionElement)
              add_terms_child(terms, child)
            else
              block(terms, child, "document/terms/#{index}")
            end
          end
          terms
        end

        # The legacy terms build attaches a termdocsource for the section's
        # source attribute; cleanup moves each one to the document root.
        def add_term_sources(node)
          source = attribute_value(node, "source")
          return if source.nil? || source.empty?

          citation_class =
            ::Metanorma::Document::Components::ReferenceElements::Citation
          citations = Array(@root.term_sources)
          source.split(",").each do |item|
            citations << citation_class.new(bibitemid: item)
          end
          @root.term_sources = citations
        end

        # The boilerplate a terms entries section opens with: the internal
        # terms statement and the terminology databases note, from the
        # document language's label pack. The label text is AsciiDoc snippet
        # markup and is parsed by the document builder's own source front end.
        def insert_terms_boilerplate(terms)
          [
            document_label("internal_terms_boilerplate"),
            document_label("term_def_boilerplate"),
          ].each_with_index do |text, i|
            next if text.nil? || text.empty?

            snippet_blocks(text).each_with_index do |block_node, j|
              block(terms, block_node, "document/terms/boilerplate/#{i}/#{j}")
            end
          end
        end

        def snippet_blocks(text)
          core = ::Metanorma::Document::Builder::Source.parse(
            text, format: :asciidoc, resolve_includes: false,
          )
          Array(core.children)
        end

        # The legacy cleanup inserts the terms boilerplate at the document's
        # first terms-entries section once, not at every nested one.
        def insert_terms_boilerplate_once(terms, node)
          return if @terms_boilerplate_done
          return unless terms_entries?(node)

          insert_terms_boilerplate(terms)
          @terms_boilerplate_done = true
        end

        # A terms section holding term entries of its own (not terms or
        # definitions subclauses) is the section the boilerplate opens.
        def terms_entries?(node)
          Array(node.children).any? do |child|
            child.is_a?(CORE::SectionElement) && term_entry?(child)
          end
        end

        def term_entry?(node)
          style = attribute_value(node, "style")
          return false if %w[.nonterm .terms .boilerplate].include?(style)

          type = clause_type(node)
          return false if %w[terms definitions].include?(type&.type)

          !term_contains_subclauses?(node)
        end

        # A subsection of a terms section is a nested terms section when it
        # holds subclauses of its own, a definitions section by its declared
        # clause type, a clause when titled as the terms section itself, and
        # a term entry otherwise.
        def add_terms_child(terms, node)
          style = attribute_value(node, "style")
          type = clause_type(node)
          if style == ".nonterm"
            append(terms, "clause", build_clause(node))
          elsif style == ".terms"
            append(terms, "terms", build_terms(node))
          elsif style == ".boilerplate"
            append(terms, "clause", build_clause(node, type: "boilerplate"))
          elsif term_contains_subclauses?(node) && style != ".term"
            append(terms, "terms", build_terms(node))
          elsif type&.type == "definitions"
            append(terms, "definitions",
                   build_definitions_section(node, type.variant))
          elsif type&.type == "terms"
            append(terms, "clause", build_clause(node))
          else
            append(terms, "term", build_term(node))
          end
        end

        # In ISO, a term has subterms unless the subclauses start immediately
        # (no definition precedes them) or the entry is labelled as grouping.
        def term_contains_subclauses?(node)
          children = Array(node.children).reject { |child| comment?(child) }
          return false unless children.any?(CORE::SectionElement)

          children.first.is_a?(CORE::SectionElement) ||
            attribute_value(node, "style") == ".grouping"
        end

        def build_definitions_section(node, type = nil)
          definitions = ::Metanorma::Standoc::Document::Sections::DefinitionSection.new
          section_identity(definitions, node,
                           type: type || clause_type(node)&.variant,
                           obligation: "normative")
          definitions.title = title_element(node)
          register_definition_section(definitions)
          previous = @in_definitions
          @in_definitions = true
          add_section_content(definitions, node)
          definitions
        ensure
          @in_definitions = previous
        end

        def build_clause(node, type: nil, obligation: nil)
          clause = ISO::Sections::IsoClauseSection.new
          clause.clause = []
          obligation ||= attribute_value(node, "obligation") ||
            current_section_obligation
          section_identity(clause, node, type: type,
                                    obligation: obligation,
                                    inline_header: true)
          clause.title = title_element(node)
          with_section_obligation(obligation) do
            if attribute_value(node, "change")
              add_amend(clause, node)
            else
              add_section_content(clause, node)
            end
          end
          clause
        end

        def current_section_obligation
          @section_obligation || "normative"
        end

        def with_section_obligation(obligation)
          previous = @section_obligation
          @section_obligation = obligation
          yield
        ensure
          @section_obligation = previous
        end

        def appendix_section?(node)
          style = attribute_value(node, "style").to_s
          style == "appendix" ||
            style.split("%").map(&:strip).include?("appendix")
        end

        # A `[change=...]` clause is an amendment instruction: its blocks
        # become the clause's <amend> (the legacy change_clauses cleanup).
        # The change attributes move onto the amend, the blocks before the
        # first quote or clause become <description>, the quote's children
        # and the clauses become <newcontent>, and the autonumber macros
        # are hoisted ahead of them.
        def add_amend(clause, node)
          numbers = extract_autonumbers(node)
          add_section_content(clause, node)
          entries = ordered_elements(clause).reject { |name, _| name == "title" }
          entries = entries.reject do |name, child|
            name == "p" && blank_paragraph?(child)
          end
          detach_children(clause)
          amend = ::Metanorma::Standoc::Document::Blocks::AmendBlock.new(
            id: "_#{Metanorma::Utils.random_uuid}",
          )
          %w(change path path_end position).each do |name|
            value = amend_attribute(node, name)
            amend.public_send("#{name}=", value) unless value.nil?
          end
          numbers.each { |number| append(amend, "autonumber", number) }
          description, newcontent, trailing = amend_parts(entries)
          append(amend, "description", amend_content(description)) unless description.empty?
          append(amend, "newcontent", amend_content(newcontent)) unless newcontent.empty?
          unless trailing.empty?
            append(amend, "description", amend_content(trailing))
          end
          append(clause, "amend", amend)
        end

        # The amend's block split: [description blocks before the first
        # quote or clause, newcontent blocks (quote unwrapped, clauses),
        # blocks trailing the last quote or clause].
        def amend_parts(entries)
          boundaries = entries.each_index.select do |index|
            %w[quote clause].include?(entries[index][0])
          end
          return [entries, [], []] if boundaries.empty?

          first = boundaries.first
          last = boundaries.last
          content = entries[first..last]
          build = content.select do |name, _|
            %w[quote clause].include?(name)
          end
          newcontent = build.flat_map do |name, child|
            name == "quote" ? ordered_elements(child) : [[name, child]]
          end
          [entries[0...first], newcontent, entries[(last + 1)..] || []]
        end

        def amend_content(entries)
          content = ::Metanorma::Standoc::Document::Blocks::AmendContentBlock.new
          entries.each { |name, child| append(content, name, child) }
          content
        end

        # A paragraph with no visible content (the paragraph an autonumber
        # macro emptied) is dropped from the amend.
        def blank_paragraph?(paragraph)
          Array(paragraph.text).all? { |run| run.to_s.strip.empty? } &&
            ordered_elements(paragraph).empty?
        end

        # A block attribute value: Ceradoc may keep the authored value's
        # surrounding quotes.
        def amend_attribute(node, name)
          value = attribute_value(node, name)
          return nil if value.nil?

          value = value.to_s.strip.sub(/\A(["'])(.*)\1\z/m, '\2').strip
          value.empty? ? nil : value
        end

        # Empty a built container's element children, so their blocks can
        # be re-homed under the amend.
        def detach_children(container)
          container.class.attributes.each do |name, definition|
            next if name == :title

            type = definition.type
            next unless type.is_a?(Class) &&
              type <= Lutaml::Model::Serializable

            container.public_send("#{name}=",
                                 definition.collection? ? [] : nil)
          end
          container.element_order = []
        end

        # The `autonumber:<type>[<value>]` macros of a change clause: the
        # legacy macro renders an <autonumber> inline and the amendment
        # cleanup hoists every one outside nested clauses to the front of
        # the amend. Returns them in document order, removing them from
        # the source tree.
        def extract_autonumbers(node)
          numbers = []
          strip_autonumbers(node, numbers, root: true)
          numbers
        end

        def strip_autonumbers(node, numbers, root: false)
          return if !root && node.is_a?(CORE::SectionElement)

          node.class.attributes.each_key do |name|
            next if name == :element_order

            value = node.public_send(name)
            if value.is_a?(Array) &&
               value.any? { |item| item.is_a?(CORE::Base) }
              removed = false
              kept = value.filter_map do |item|
                if autonumber_inline?(item)
                  numbers << autonumber_model(item)
                  removed = true
                  next
                end
                strip_autonumbers(item, numbers) if item.is_a?(CORE::Base)
                item
              end
              next unless removed

              node.public_send("#{name}=", kept)
              clear_emptied_content(node) if name == :children && kept.empty?
            elsif value.is_a?(CORE::Base)
              strip_autonumbers(value, numbers)
            end
          end
        end

        # A paragraph whose only inline was an autonumber macro keeps the
        # macro's flattened text as its content string; an emptied
        # paragraph is blank (the legacy cleanup drops it).
        def clear_emptied_content(node)
          return unless node.class.attributes.key?(:content)

          node.content = ""
          node.lines = [] if node.class.attributes.key?(:lines)
        end

        def autonumber_inline?(node)
          node.is_a?(CORE::InlineElement) &&
            node.resolve_format_type == "autonumber"
        end

        def autonumber_model(node)
          ::Metanorma::Standoc::Document::Blocks::AutoNumber.new(
            type: node.target.to_s, value: node.content.to_s,
          )
        end

        def add_section_content(section, node)
          children = Array(node.children)
          consumed = {}.compare_by_identity
          footnotes = figure_footnote_paragraphs(children, consumed)
          register_figure_footnotes(footnotes)
          children.each_with_index do |child, index|
            next if comment?(child) || consumed[child]

            if child.is_a?(CORE::BibliographyEntry)
              if section.is_a?(
                ::Metanorma::Standoc::Document::Sections::StandardReferencesSection
              )
                append(section, "bibitem", resolve_entry(child))
              else
                block(section, child, "document/#{section.id}/#{index}")
              end
            elsif child.is_a?(CORE::Bibliography)
              if section.is_a?(
                ::Metanorma::Standoc::Document::Sections::StandardReferencesSection
              )
                Array(child.entries).each do |entry|
                  append(section, "bibitem", resolve_entry(entry))
                end
              else
                # A `[bibliography]` section after a subsection: the source
                # front end nests the bibliography in the preceding section;
                # the references belong to the document bibliography.
                add_references(@root, child,
                               normative: normative_references?(child))
              end
            elsif child.is_a?(CORE::SectionElement)
              if appendix_section?(child) && child.level == 1
                append(section, "appendix", build_clause(child))
              elsif (type = clause_type(child))&.type == "definitions"
                append(section, "definitions",
                       build_definitions_section(child, type.variant))
              else
                append(section, "clause", build_clause(child))
              end
            else
              block(section, child, "document/#{section.id}/#{index}")
            end
          end
        end

        # Register every term entry's designations before building the terms
        # section, so a term reference resolves to a designation defined later
        # in the section (the legacy lookup reads the whole section). A term
        # with a domain is anchored and named by its domain-qualified
        # designation ("<domain> term"); a designation unique document-wide
        # also resolves by its bare name.
        def register_term_designations(node)
          entries = []
          collect_term_entries(node, entries)
          names = entries.flat_map { |entry| [entry[:name]] + entry[:macros] }
          unique = names.tally.select { |_, count| count == 1 }.keys
          entries.each do |entry|
            anchor = entry[:anchor]
            primary = entry[:primary]
            register_term_designation(primary, anchor, designation: primary)
            if entry[:domain] && unique.include?(entry[:name])
              register_term_designation(entry[:name], anchor,
                                        designation: primary)
            end
            entry[:macros].each do |name|
              register_term_designation(
                domain_designation(entry[:domain], name), anchor,
                designation: primary
              )
              if entry[:domain] && unique.include?(name)
                register_term_designation(name, anchor, designation: primary)
              end
            end
          end
        end

        def collect_term_entries(node, entries)
          Array(node.children).each do |child|
            next unless child.is_a?(CORE::SectionElement)

            if term_entry?(child)
              entries << term_entry_info(child)
            end
            collect_term_entries(child, entries)
          end
        end

        def term_entry_info(node)
          name = node.title.to_s
          domain = term_domain(node)
          {
            name: name,
            domain: domain,
            primary: domain_designation(domain, name),
            anchor: term_anchor(node),
            macros: term_designation_macro_names(node),
          }
        end

        def term_designation_macro_names(node)
          names = []
          Array(node.children).each do |child|
            if child.is_a?(CORE::SectionElement)
              names.concat(term_designation_macro_names(child))
            elsif child.is_a?(CORE::ParagraphBlock)
              term_designation_macros(child).each do |macro, name|
                names << name if %w(preferred admitted deprecates).include?(macro)
              end
            end
          end
          names
        end

        # The designation macros of a paragraph: their macro kinds and
        # designated names, in source order. The CoreModel merges
        # consecutive macro lines into one paragraph, so a paragraph may
        # carry several.
        def term_designation_macros(block)
          return [] unless block.is_a?(CORE::ParagraphBlock)

          children = Array(block.children).reject { |c| whitespace_text?(c) }
          return [] if children.empty?

          macros = children.map do |child|
            next unless child.is_a?(CORE::TermElement)

            macro = DESIGNATION_MACROS[child.format_type.to_s]
            macro && [macro, child.content.to_s]
          end
          macros.include?(nil) ? [] : macros
        end

        def term_domain(node)
          Array(node.children).each do |child|
            term_designation_macros(child).each do |macro, name|
              return name if macro == "domain"
            end
          end
          nil
        end

        def domain_designation(domain, name)
          domain && !domain.empty? ? "<#{domain}> #{name}" : name
        end

        def term_anchor(node)
          @term_anchors ||= {}
          @term_anchors[node.object_id] ||=
            authored_anchor(node) ||
            unique_anchor("term", primary_designation(node))
        end

        def primary_designation(node)
          domain_designation(term_domain(node), node.title.to_s)
        end

        # A term entry held as a Glossarist concept: the designations and
        # their normative status, the domain, the definition, the notes to
        # entry and the term sources. The concept's definition and notes carry
        # the semantic markup of the ISO block models, serialized by
        # lutaml-model; the transform parses it back to the document models.
        def term_concept(node)
          @term_concepts ||= {}
          @term_concepts[node.object_id] ||= build_term_concept(node)
        end

        def build_term_concept(node)
          designations = [["preferred", node.title.to_s]]
          domain = nil
          verbal = nil
          notes = []
          examples = []
          sources = []
          base = "document/term/#{term_anchor(node)}"
          Array(node.children).each_with_index do |child, index|
            next if comment?(child)

            at = "#{base}/#{index}"
            if term_note?(child)
              notes << build_termnote(child, at)
            elsif child.is_a?(CORE::ExampleBlock) || example_paragraph?(child)
              examples << build_termexample(child, at)
            elsif child.is_a?(CORE::ReviewerBlock)
              # A review annotation is relocated to the document's
              # annotation container, out of the term entry.
              reviewer_annotation(child, at)
            elsif term_source?(child)
              sources << term_concept_source(child, at)
            elsif child.is_a?(CORE::ParagraphBlock)
              macros = term_designation_macros(child)
              if macros.empty?
                verbal ||= new_verbal_definition
                append(verbal, "p", paragraph(child, "#{at}/p", authored: false))
              else
                macros.each do |macro, name|
                  if macro == "domain"
                    domain = name
                  elsif Terminology::DESIGNATION_STATUSES.key?(macro)
                    designations << [Terminology::DESIGNATION_STATUSES[macro], name]
                  end
                end
              end
            elsif definition_block?(child)
              verbal ||= new_verbal_definition
              block(verbal, child, at)
            elsif term_entry_block?(child)
              # Attached directly to the term model by build_term; the
              # concept model carries no representation for these blocks.
              next
            elsif nested_term_section?(child)
              # Attached directly to the term model by build_term.
              next
            else
              unsupported(child, at, "term entry block")
            end
          end
          Terminology.concept(
            anchor: term_anchor(node),
            designations: designations,
            domain: domain,
            definition: verbal,
            notes: notes,
            examples: examples,
            sources: sources,
            language: @node&.attr("language") || "en",
          )
        end

        def new_verbal_definition
          ISO::Terms::VerbalDefinition.new(id: "_#{Metanorma::Utils.random_uuid}")
        end

        # A `[example]` styled open paragraph in a term entry is the
        # entry's example, as the legacy AsciiDoc parser makes it.
        def example_paragraph?(node)
          node.is_a?(CORE::ParagraphBlock) &&
            node.attr("style").to_s.strip == "example"
        end

        def definition_block?(node)
          node.is_a?(CORE::ListBlock) || node.is_a?(CORE::DefinitionList) ||
            node.is_a?(CORE::StemBlock) || node.is_a?(CORE::Table) ||
            node.is_a?(CORE::Image)
        end

        # Direct blocks of a term entry that stay on the term rather than
        # inside its definition: quotes, sourcecode and admonitions (the
        # legacy term children cleanup keeps them outside the definition).
        def term_entry_block?(node)
          node.is_a?(CORE::QuoteBlock) ||
            node.is_a?(CORE::SourceBlock) ||
            node.is_a?(CORE::ListingBlock) ||
            (node.is_a?(CORE::AnnotationBlock) &&
              !node.is_a?(CORE::ReviewerBlock) && !term_note?(node))
        end

        # The term entry's block as a Glossarist concept source: the cited
        # document and locality in the Citation, the modification text as the
        # semantic markup of its paragraph.
        def term_concept_source(paragraph, path)
          children = Array(paragraph.children).reject { |child| whitespace_text?(child) }
          reference = children.first
          unsupported(reference, path, "term source concept") unless reference.is_a?(CORE::CrossReferenceElement)

          modification_children = trim_term_source_comma(children[1..] || [])
          modification = unless modification_children.empty?
                           paragraph_block(
                             CORE::ParagraphBlock.new(
                               children: modification_children,
                             ),
                             "#{path}/modification",
                           )
                         end
          Terminology.source(
            status: source_status(paragraph, modification_children),
            type: source_type(paragraph),
            origin: source_origin_model(reference),
            modification: modification,
          )
        end

        # A term entry transformed from its Glossarist concept into the ISO
        # term model.
        def build_term(node)
          term = Terminology.iso_term(term_concept(node))
          term.anchor = term_anchor(node)
          apply_term_title_content(term, node)
          append_term_entry_blocks(term, node)
          append_nested_terms(term, node)
          register_term_designation(primary_designation(node), term.anchor)
          term
        end

        # A term entry nested under another term entry (a term whose
        # definition precedes its subterms): the subterm entry becomes a
        # nested term model of its parent.
        def append_nested_terms(term, node)
          Array(node.children).each do |child|
            next unless nested_term_section?(child)

            append(term, "term", build_term(child))
          end
        end

        def nested_term_section?(node)
          node.is_a?(CORE::SectionElement) && term_entry?(node)
        end

        # The term entry's direct blocks (quotes, sourcecode, admonitions)
        # the concept model does not hold.
        def append_term_entry_blocks(term, node)
          Array(node.children).each_with_index do |child, index|
            next unless term_entry_block?(child)

            block(term, child,
                  "document/term/#{term_anchor(node)}/#{index}")
          end
        end

        # The preferred designation's <name> is rebuilt from the term
        # section's title children when the title carries a review bookmark.
        def apply_term_title_content(term, node)
          children = Array(node.title_children)
          return unless children.any? do |child|
            child.is_a?(CORE::InlineElement) &&
              child.resolve_format_type == "anchor"
          end

          preferred = Array(term.preferred).first or return
          expression = preferred.expression or return
          name = ::Metanorma::Standoc::Document::Terms::TermNameElement.new
          inline_content(name, node, "document/term/#{term_anchor(node)}/name",
                         children: children)
          expression.name = [name]
        end

        # A term source paragraph (the `[.source]` role): a cross-reference,
        # optionally followed by the modification text after a comma. The
        # role itself does not survive the CoreModel conversion; this shape
        # identifies it.
        def term_source?(node)
          return false unless node.is_a?(CORE::ParagraphBlock)

          children = Array(node.children).reject { |child| whitespace_text?(child) }
          first = children.first
          return false unless first.is_a?(CORE::CrossReferenceElement)

          rest = children[1..] || []
          rest.empty? ||
            (rest.first.is_a?(CORE::TextContent) &&
             rest.first.text.to_s.start_with?(","))
        end

        # The modification text after the cited cross reference: the leading
        # comma separating it from the citation is not part of the text, and
        # the inline markup (monospace, emphasis) is kept.
        def trim_term_source_comma(children)
          rest = children.dup
          first = rest.first
          if first.is_a?(CORE::TextContent)
            text = first.text.to_s.sub(/\A\s*,\s*/, "")
            if text.empty?
              rest.shift
            else
              rest[0] = CORE::TextContent.new(text: text)
            end
          end
          rest.reject { |child| whitespace_text?(child) }
        end

        def term_note?(node)
          node.is_a?(CORE::AnnotationBlock) &&
            node.annotation_type.to_s.casecmp("note").zero?
        end

        def build_termnote(node, path)
          note = block_identity(ISO::Terms::TermNote.new, node, path)
          inlines, blocks = Array(node.children).partition { |child| inline_child?(child) }
          unless inlines.empty?
            append(note, "p", paragraph(node, "#{path}/p", authored: false,
                                                   children: inlines))
          end
          blocks.each_with_index { |child, index| block(note, child, "#{path}/#{index}") }
          note
        end

        # An example inside a term entry: the legacy front end emits it as
        # a termexample of the term (Blocks#example, term_example).
        def build_termexample(node, path)
          example = block_identity(ISO::Terms::TermExample.new, node, path)
          inlines, blocks = Array(node.children).partition { |child| inline_child?(child) }
          unless inlines.empty?
            append(example, "p", paragraph(node, "#{path}/p", authored: false,
                                                        children: inlines))
          end
          blocks.each_with_index do |child, index|
            block(example, child, "#{path}/#{index}")
          end
          example
        end


        # The cited item's primary identifier, its spaces non-breaking (the
        # legacy docid rendering).
        # A cross reference to a bibliography anchor is the citation eref:
        # the target resolves to the entry's rendered identifier (citation
        # text, its spaces non-breaking).
        def reference_citation(target)
          bibitem_citeas(target)
        end

        def bibitem_citeas(bibitemid)
          item = bibitems[bibitemid.to_s] or return nil
          formatted_citeas_identifier(citeas_identifier(item))
        end

        # The legacy ISO unpub_footnotes cleanup: the first citation of a
        # bibliographic entry carrying an Unpublished-Status note is followed
        # by the note as a footnote.
        def eref_status_footnote(element)
          bibitemid = element.bibitemid.to_s
          @eref_status_noted ||= {}
          return nil if bibitemid.empty? || @eref_status_noted[bibitemid]

          item = bibitems[bibitemid] or return nil
          note = Array(item.note).find do |note|
            note.type.to_s.split(",").map(&:strip).include?("Unpublished-Status")
          end or return nil
          @eref_status_noted[bibitemid] = true
          text = status_note_text(note.content.to_s)
          fn = C::Inline::FnElement.new(id: "_#{Metanorma::Utils.random_uuid}")
          append(fn, "p", paragraph(CORE::ParagraphBlock.new(content: text),
                                    "document/eref/status", authored: false))
          fn.reference = footnote_reference(fn)
          fn
        end

        def status_note_text(content)
          content.strip.sub(/\A<p[^>]*>/m, "").sub(%r{</p>\z}, "")
        end

        LOCALITY_TYPES = %w[
          section clause part paragraph chapter page title line whole table
          annex figure note list example volume issue time anchor
        ].freeze


        def bibitems
          @bibitems ||= {}
        end


        def whitespace_text?(node)
          node.is_a?(CORE::TextContent) && node.text.to_s.strip.empty?
        end

        def paragraph_block(paragraph, path)
          paragraph(paragraph, path)
        end

        def section_identity(section, node, type: nil, obligation: nil, inline_header: false)
          section.id = "_#{Metanorma::Utils.random_uuid}"
          if (anchor = authored_anchor(node))
            section.anchor = anchor
          end
          declared = type || attribute_value(node, "type")
          if declared && section.class.attributes.key?(:type)
            section.type = declared
          end
          if (level = attribute_value(node, "level")) &&
              section.class.attributes.key?(:level)
            section.level = level
          end
          section.obligation = obligation.to_s.delete('"') if obligation
          unless amendment_document?
            section.inline_header = inline_header && section_inline_header?(node) if inline_header
          end
          section
        end

        def section_inline_header?(node)
          value = attribute_value(node, "inline-header")
          return value == "true" unless value.nil?

          style = attribute_value(node, "style").to_s
          style.split("%").map(&:strip).include?("inline-header")
        end

        # The legacy ISO section cleanup deletes every inline-header
        # attribute of an amendment or technical-corrigendum document (the
        # boilerplate is added later and keeps its own).
        def amendment_document?
          value = @node&.attr("doctype").to_s.gsub(/\s+/, "-").downcase
          %w(amendment technical-corrigendum).include?(value)
        end

        def title_element(text)
          if text.is_a?(CORE::SectionElement) ||
              text.is_a?(CORE::HeaderElement)
            node = text
            title_children = Array(node.title_children)
            unless title_children.empty?
              title = C::Inline::TitleWithAnnotationElement.new(
                id: "_#{Metanorma::Utils.random_uuid}",
              )
              inline_content(title, node, "document/title",
                             children: title_children)
              return title unless empty_title?(title)
              return nil
            end
            text = node.title
          elsif text.is_a?(CORE::Bibliography)
            text = text.title
          end
          value = title_text(text)
          return nil if value.empty?

          title = C::Inline::TitleWithAnnotationElement.new(
            id: "_#{Metanorma::Utils.random_uuid}",
          )
          append(title, "#text", value)
          title
        end

        def attribute_value(node, name)
          value = node.attr(name.to_s)
          return value.to_s unless value.nil?
          return unless node.is_a?(CORE::SectionElement)

          entry = Array(node.attributes&.entries).find do |item|
            item.key.to_s == name.to_s
          end
          entry&.value&.to_s
        end

        # The section title as written: the declarative clause-type table
        # normalizes markup, case, whitespace and a trailing period.
        def section_title(node)
          node.title.to_s.gsub(/<[^<>]+>/, "").strip
        end

        # Legacy sectiontype() suppresses a repeated top-level section
        # header: the raw header (lowercased title or explicit heading) is
        # tracked, and a duplicate without an authored heading falls through
        # to a plain clause. Directives Part 2 repeats "Terms and
        # definitions" as clause 16 after clause 3; clause 16 is a clause,
        # not a second terms section.
        def duplicate_section_header?(node)
          heading = heading_attribute(node)
          raw = raw_section_header(node)
          seen = (@seen_section_headers ||= {})
          duplicate = heading.nil? && seen[raw]
          seen[heading ? heading.downcase : raw] = true unless raw.empty?
          duplicate
        end

        def raw_section_header(node)
          heading_attribute(node) ||
            section_title(node).to_s
              .gsub(%r{<index>.*?</index>}m, "")
              .gsub(%r{<fn[^<>]*>.*?</fn>}m, "")
              .gsub(/<[^<>]+>/, "")
              .strip.downcase.sub(/\.$/, "")
        end

        # The clause type of a section. An authored `heading` block
        # attribute names the section type first (legacy sectiontype1): a
        # heading naming no declared type (`[heading=clause]`) keeps the
        # section a plain clause whatever its title. Otherwise an authored
        # `[type=...]` declaration wins over the title; the title is
        # resolved through the declarative clause-type declarations (any
        # language the i18n label packs carry); nil is a plain clause.
        def clause_type(node)
          if @in_definitions && node.is_a?(CORE::SectionElement)
            return definitions_entry(node)
          end
          if (heading = heading_attribute(node))
            return heading_type(heading)
          end

          types = ::Metanorma::Document::ClauseTypes.default
          authored = attribute_value(node, "type")
          if authored && !authored.strip.empty?
            declared = types.entry_for_type(authored)
            return declared if declared
          end
          declared = title_clause_type(section_title(node))
          return declared if declared

          style = attribute_value(node, "style").to_s.strip.sub(/\A\./, "")
          return nil if style.empty?

          types.entry_for_type(style)
        end

        # A subsection of a definitions clause is itself a definitions
        # clause (the legacy symbols_parse recurses into its subclauses).
        def definitions_entry(node)
          ::Metanorma::Document::ClauseTypes::Entry.new(
            type: "definitions", element: "definitions",
            attributes: {}, variant: definitions_variant(node), language: nil,
          )
        end

        def definitions_variant(node)
          case raw_section_header(node)
          when "symbols" then "symbols"
          when "abbreviated terms", "abbreviations" then "abbreviated_terms"
          end
        end

        # The title-to-type lookup; a flavor may restrict the label packs
        # legacy recognition read (PLATEAU reads the English streamlines).
        def title_clause_type(title)
          ::Metanorma::Document::ClauseTypes.default.type_for(
            title, language: document_language,
          )
        end

        # The `[heading=...]` block attribute: nil when absent or blank;
        # Ceradoc may keep the authored value's surrounding quotes.
        def heading_attribute(node)
          value = attribute_value(node, "heading")
          return nil if value.nil?

          value = value.to_s.strip.sub(/\A"(.*)"\z/m, '\1').strip
          value.empty? ? nil : value
        end

        # The declared entry for a heading value; nil when the heading names
        # no declared type.
        def heading_type(heading)
          types = ::Metanorma::Document::ClauseTypes.default
          types.entry_for_type(heading) || title_clause_type(heading)
        end

        # ---- boilerplate ----------------------------------------------------

        # The flavor's boilerplate: the AsciiDoc template in the document
        # language, Liquid-expanded from the model (document scheme, stage,
        # agency, copyright years), parsed by the document builder's own
        # source front end, and built into the boilerplate model.
        def add_boilerplate(root)
          return unless root.class.attributes.key?(:boilerplate)

          path = boilerplate_template_path or return
          rendered = Liquid::Template.parse(
            File.read(path, encoding: "UTF-8"),
          ).render(boilerplate_template_vars(root))
          root.boilerplate = boilerplate_model(rendered)
        end

        def boilerplate_template_path
          file = case document_language
                 when "fr" then "boilerplate-fr.adoc"
                 when "ru" then "boilerplate-ru.adoc"
                 else "boilerplate.adoc"
                 end
          path = File.expand_path("../#{file}", __dir__)
          File.file?(path) ? path : nil
        end

        def boilerplate_template_vars(root)
          bibdata = root.bibdata
          copyright = Array(bibdata&.copyright).map do |entry|
            { "from" => entry.from.to_s }
          end
          {
            "document_scheme" => @converter&.document_scheme(@node)&.to_s,
            "stage_int" => bibdata_stage(bibdata),
            "agency" => boilerplate_agency(bibdata),
            "bibdata" => { "copyright" => copyright },
            "blank" => "",
          }
        end

        def bibdata_stage(bibdata)
          bibdata&.status&.stage&.content.to_s.to_i
        end

        def boilerplate_agency(bibdata)
          contrib = Array(bibdata&.contributor).find do |c|
            Array(c.role).any? { |r| r.type.to_s == "publisher" }
          end
          abbreviation = contrib&.organization&.abbreviation
          value = abbreviation&.content.to_s.strip
          value.empty? ? "ISO" : value
        end

        def boilerplate_model(rendered)
          rendered, aligns = strip_align_directives(rendered)
          core = ::Metanorma::Document::Builder::Source.parse(
            rendered, format: :asciidoc, resolve_includes: false,
          )
          @boilerplate_align = align_paragraphs(core, aligns)
          boilerplate = ::Metanorma::Standoc::Document::Boilerplate.new
          Array(core.children).each_with_index do |node, index|
            next unless node.is_a?(CORE::SectionElement)

            element = node.title.to_s.strip
            attr_name = element.tr("-", "_").to_sym
            next unless boilerplate.class.attributes.key?(attr_name)

            statement = boilerplate_statement(node, "document/boilerplate/#{index}")
            append(boilerplate, element, statement)
          end
          boilerplate
        end

        # Ceradoc's AsciiDoc CoreModel does not carry a paragraph's block
        # attribute list ([align=left]); the boilerplate directive is read
        # off the template and paired with its paragraph by its first line.
        def strip_align_directives(rendered)
          aligns = []
          lines = rendered.lines
          lines.each_with_index do |line, i|
            match = /\A\[align=([A-Za-z]+)\]\s*\z/.match(line) or next
            following = lines[(i + 1)..].find do |l|
              stripped = l.strip
              !stripped.empty? && !stripped.start_with?("[", "=")
            end
            aligns << [match[1], following.to_s.strip.sub(/\s+\+\z/, "")] unless following.nil?
            lines[i] = ""
          end
          [lines.join, aligns]
        end

        def align_paragraphs(core, aligns)
          map = {}.compare_by_identity
          return map if aligns.empty?

          paragraphs = []
          collect_paragraphs(core, paragraphs)
          aligns.each do |align, start_text|
            paragraph = paragraphs.find do |para|
              para.content.to_s.strip.start_with?(start_text)
            end
            map[paragraph] = align if paragraph
          end
          map
        end

        def collect_paragraphs(node, out)
          return unless node

          if node.is_a?(CORE::ParagraphBlock)
            out << node
            return
          end
          Array(node.children).each { |child| collect_paragraphs(child, out) }
        end

        def boilerplate_statement(node, path)
          statement = ::Metanorma::Standoc::Document::Sections::ContentSection.new
          Array(node.children).each_with_index do |child, index|
            if child.is_a?(CORE::SectionElement)
              append(statement, "clause",
                     boilerplate_clause(child, "#{path}/#{index}"))
            elsif child.is_a?(CORE::ParagraphBlock)
              append(statement, "p", boilerplate_paragraph(child, "#{path}/#{index}"))
            else
              block(statement, child, "#{path}/#{index}")
            end
          end
          statement
        end

        def boilerplate_clause(node, path)
          clause = ::Metanorma::Standoc::Document::Sections::ContentSection.new(
            id: "_#{Metanorma::Utils.random_uuid}",
            obligation: "normative", inline_header: false,
          )
          anchor = node.id.to_s
          clause.anchor = anchor unless anchor.empty?
          title = node.title.to_s.strip
          title = "" if title == "{blank}"
          clause.title = title_element(title) unless title.empty?
          Array(node.children).each_with_index do |child, index|
            if child.is_a?(CORE::ParagraphBlock)
              append(clause, "p", boilerplate_paragraph(child, "#{path}/#{index}"))
            else
              block(clause, child, "#{path}/#{index}")
            end
          end
          clause
        end

        def boilerplate_paragraph(node, path)
          paragraph = C::Paragraphs::ParagraphBlock.new(
            id: "_#{Metanorma::Utils.random_uuid}"
          )
          anchor = node.id.to_s
          paragraph.anchor = anchor unless anchor.empty?
          align = attribute_value(node, "align") ||
            (@boilerplate_align || {})[node]
          paragraph.alignment = align if align
          boilerplate_inline(paragraph, node, path)
          paragraph
        end

        SPAN_MACRO = /span:([\w-]+)\[([^\]]*)\]/
        EMAIL_PATTERN = /[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}/

        # The boilerplate template's inline content: the XML entity
        # references, the `span:class[text]` macro and bare e-mail
        # addresses the template uses.
        def boilerplate_inline(paragraph, node, path)
          Array(node.children).each_with_index do |child, index|
            if child.is_a?(CORE::TextContent)
              boilerplate_text(paragraph, child.text.to_s)
            else
              inline(paragraph, child, "#{path}/#{index}")
              append(paragraph, "#text", " ") if
                child.is_a?(CORE::HardLineBreakElement)
            end
          end
        end

        def boilerplate_text(paragraph, text)
          rest = text
          loop do
            match = boilerplate_inline_match(rest)
            break unless match

            before = rest[0, match.begin(0)]
            append(paragraph, "#text", decode_entities(before)) unless before.empty?
            boilerplate_inline_element(paragraph, match)
            rest = rest[match.end(0)..].to_s
          end
          append(paragraph, "#text", decode_entities(rest)) unless rest.empty?
        end

        def boilerplate_inline_match(text)
          span = SPAN_MACRO.match(text)
          email = EMAIL_PATTERN.match(text)
          return span if email.nil?
          return email if span.nil?

          span.begin(0) <= email.begin(0) ? span : email
        end

        def boilerplate_inline_element(paragraph, match)
          if match.regexp == SPAN_MACRO
            span = C::Inline::SpanElement.new(class_attr: match[1])
            inner = decode_entities(match[2])
            append(span, "#text", inner) unless inner.empty?
            append(paragraph, "span", span)
          else
            append(paragraph, "link",
                   C::Inline::LinkElement.new(target: "mailto:#{match[0]}"))
          end
        end

        def decode_entities(text)
          ::Metanorma::Utils.unescape_html(text)
        end

        def document_language
          @node&.attr("language")
        end
      end
    end
  end
end
