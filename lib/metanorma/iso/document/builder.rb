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

        def build_body(root, body)
          root.preface ||= ISO::Sections::IsoPreface.new
          root.preface.foreword ||= []
          root.sections.clause ||= []
          root.annex ||= []
          root.bibliography ||= ::Metanorma::Standoc::Document::Sections::BibliographySection.new
          root.bibliography.references ||= []

          # Resolve the bibliography entries before the body is built, so a
          # term source can read the cited item's identifier.
          prefetch_bibliography(body)

          leading = []
          body.each do |node|
            if node.is_a?(CORE::SectionElement) || node.is_a?(CORE::Bibliography)
              break
            end
            leading << node if node.is_a?(CORE::ParagraphBlock)
          end
          add_foreword(root, leading) unless leading.empty?

          body.each do |node|
            case node
            when CORE::SectionElement
              add_iso_section(root, node)
            when CORE::Bibliography
              add_references(root, node,
                             normative: normative_references?(node))
            end
          end
          add_boilerplate(root)
          root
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

        def add_iso_section(root, node)
          type = clause_type(node)
          style = attribute_value(node, "style")
          obligation = attribute_value(node, "obligation") || "normative"

          if style == "appendix" && node.level == 1
            add_annex(root, node, obligation)
          elsif type&.type == "foreword"
            add_foreword(root, Array(node.children))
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
          annex.title = title_element(node.title)
          add_section_content(annex, node)
          append(root, "annex", annex)
        end

        def add_introduction(root, node, obligation)
          introduction = ISO::Sections::IsoClauseSection.new
          section_identity(introduction, node, obligation: "informative")
          introduction.title = title_element(node.title)
          add_section_content(introduction, node)
          root.preface.introduction = introduction
        end

        def add_foreword(root, nodes)
          foreword = ISO::Sections::IsoForewordSection.new
          foreword.id = "_#{Metanorma::Utils.random_uuid}"
          foreword.obligation = "informative"
          foreword.title = title_element("Foreword")
          Array(nodes).each_with_index do |node, index|
            block(foreword, node, "document/foreword/#{index}")
          end
          append(root.preface, "foreword", foreword)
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
            document_label(normative ? "normref" : "bibliography") || node.title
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
            references.references =
              renumber_references(sort_references(references.references))
          end
          append(root.bibliography, "references", references)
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
          @bibliography ||= ::Metanorma::Document::Builder::Bibliography.new(@converter, @node)
        end

        def prefetch_bibliography(nodes)
          Array(nodes).each do |node|
            case node
            when CORE::BibliographyEntry
              resolve_entry(node)
            when CORE::Bibliography
              Array(node.entries).each { |entry| resolve_entry(entry) }
            end
            next unless node.respond_to?(:children)

            prefetch_bibliography(node.children)
          end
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
          Array(item.relation).each do |relation|
            smartformat_item(relation.bibitem) if relation.bibitem
          end
          item
        end

        def smartformat_field(field)
          content = field.content
          return unless content.is_a?(String)

          formatted = Metanorma::Utils.smartformat(content)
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

        def withdrawn_note(item)
          Array(item.relation).each do |relation|
            withdrawn_note(relation.bibitem) if relation.bibitem
          end
          return if unpublished_status_note?(item)
          return unless withdrawn_reference?(item)

          message = replacement_standard(item)
          text = if message
                   document_label("cancelled_and_replaced").to_s.gsub("%") { message }
                 else
                   document_label("withdrawn").to_s
                 end
          item.note << ::Relaton::Bib::Note.new(
            type: "Unpublished-Status",
            content: %(<p id="_#{Metanorma::Utils.random_uuid}">#{text}</p>),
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
          terms = ISO::Sections::IsoTermsSection.new
          section_identity(terms, node, obligation: "normative")
          terms.title = title_element(node.title)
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
          definitions.title = title_element(node.title)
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
          section_identity(clause, node, type: type,
                                    obligation: obligation || attribute_value(node, "obligation") || "normative",
                                    inline_header: true)
          clause.title = title_element(node.title)
          add_section_content(clause, node)
          clause
        end

        def add_section_content(section, node)
          Array(node.children).each_with_index do |child, index|
            next if comment?(child)

            if child.is_a?(CORE::SectionElement)
              append(section, "clause", build_clause(child))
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
            else
              collect_term_entries(child, entries)
            end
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
              macro, name = term_designation_macro(child)
              names << name if %w(preferred admitted deprecates).include?(macro)
            end
          end
          names
        end

        # A paragraph holding a single designation macro: its macro kind and
        # designated name.
        def term_designation_macro(block)
          return unless block.is_a?(CORE::ParagraphBlock)

          children = Array(block.children).reject { |c| whitespace_text?(c) }
          return unless children.size == 1 && children.first.is_a?(CORE::TermElement)

          [DESIGNATION_MACROS[children.first.format_type.to_s],
           children.first.content.to_s]
        end

        def term_domain(node)
          Array(node.children).each do |child|
            macro, name = term_designation_macro(child)
            return name if macro == "domain"
          end
          nil
        end

        def domain_designation(domain, name)
          domain && !domain.empty? ? "<#{domain}> #{name}" : name
        end

        def term_anchor(node)
          @term_anchors ||= {}
          @term_anchors[node.object_id] ||=
            unique_anchor("term", primary_designation(node))
        end

        def primary_designation(node)
          domain_designation(term_domain(node), node.title.to_s)
        end

        # A term entry in its source form: the preferred designation from the
        # title, then the entry's blocks as written — the designation and
        # domain macros in their own paragraphs, the definition paragraphs
        # and other definition blocks, the notes to entry and the term
        # sources.
        def build_term(node)
          term = ISO::Terms::IsoTerm.new(id: "_#{Metanorma::Utils.random_uuid}")
          term.anchor = term_anchor(node)
          register_term_designation(primary_designation(node), term.anchor)
          append(term, "preferred", term_designation(node.title))
          definition_blocks = []
          Array(node.children).each_with_index do |child, index|
            next if comment?(child)

            at = "document/term/#{index}"
            if term_note?(child)
              append(term, "termnote", build_termnote(child, at))
            elsif term_source?(child)
              append(term, "source", build_term_source(child, at))
            elsif child.is_a?(CORE::ParagraphBlock)
              term_paragraph_block(term, child, at, definition_blocks)
            elsif definition_block?(child)
              definition_blocks << [child, at]
            else
              block(term, child, at)
            end
          end
          unless definition_blocks.empty?
            append(term, "definition", build_term_definition(definition_blocks))
          end
          term
        end

        # A paragraph of a term entry: a designation or domain macro alone in
        # the paragraph is the designation it names, lifted onto the term; a
        # definition paragraph is a block of the term's definition.
        def term_paragraph_block(term, node, path, definition_blocks = [])
          children = Array(node.children).reject { |child| whitespace_text?(child) }
          macro = children.size == 1 && children.first.is_a?(CORE::TermElement) &&
                    DESIGNATION_MACROS[children.first.format_type.to_s]
          if macro == "domain"
            append(term, "domain",
                   ISO::Terms::TermDomainElement.new(text: children.first.content.to_s))
          elsif macro
            name = children.first.content.to_s
            append(term, macro, term_designation(name))
          else
            definition_blocks << [node, path]
          end
        end

        # The legacy term definition grammar: the term's definition blocks
        # (paragraphs, lists, figures, formulas, tables) grouped into one
        # definition, its paragraphs and lists in a verbal definition.
        def definition_block?(node)
          node.is_a?(CORE::ListBlock) || node.is_a?(CORE::DefinitionList) ||
            node.is_a?(CORE::StemBlock) || node.is_a?(CORE::Table) ||
            node.is_a?(CORE::Image)
        end

        def build_term_definition(blocks)
          definition = ISO::Terms::TermDefinition.new(
            id: "_#{Metanorma::Utils.random_uuid}"
          )
          verbal = ISO::Terms::VerbalDefinition.new(
            id: "_#{Metanorma::Utils.random_uuid}"
          )
          blocks.each_with_index do |(child, path), index|
            if child.is_a?(CORE::ParagraphBlock)
              append(verbal, "p",
                     paragraph(child, "#{path}/p", authored: false))
            else
              block(verbal, child, "#{path}/#{index}")
            end
          end
          definition.verbal_definition = verbal
          definition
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

        def term_note?(node)
          node.is_a?(CORE::AnnotationBlock) &&
            node.annotation_type.to_s.casecmp("note").zero?
        end

        def build_termnote(node, path)
          note = ISO::Terms::TermNote.new(id: id(node, path))
          inlines, blocks = Array(node.children).partition { |child| inline_child?(child) }
          unless inlines.empty?
            append(note, "p", paragraph(node, "#{path}/p", authored: false,
                                                   children: inlines))
          end
          blocks.each_with_index { |child, index| block(note, child, "#{path}/#{index}") }
          note
        end

        # The term source as the source wrote it: the origin carries the
        # cited item's identifier and the cited locality, and the modification
        # is the sentence after the reference, without the separating comma.
        def build_term_source(paragraph, path)
          children = Array(paragraph.children).reject { |child| whitespace_text?(child) }
          reference = children.first
          unsupported(reference, path, "term source concept") unless reference.is_a?(CORE::CrossReferenceElement)

          text = children[1..].grep(CORE::TextContent).map(&:text).join.strip
          text = text.delete_prefix(",").lstrip if text.start_with?(",")
          origin = ::Metanorma::Document::Components::ReferenceElements::SourceOrigin.new(
            bibitemid: reference.target,
            type: "inline",
            citeas: bibitem_citeas(reference.target),
            locality_stack: term_source_localities(reference.content.to_s),
          )
          source = ISO::Terms::TermSource.new(
            status: text.empty? ? "identical" : "modified",
            type: "authoritative",
            origin: origin,
          )
          unless text.empty?
            source.modification = ::Metanorma::Document::Components::ReferenceElements::SourceModification.new(
              p: [paragraph_block(CORE::ParagraphBlock.new(content: text),
                                  "#{path}/modification")],
            )
          end
          source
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
          identifier = Array(item.docidentifier).find(&:primary) ||
            Array(item.docidentifier).first
          identifier&.content&.to_s&.gsub(" ", "\u00a0")
        end

        LOCALITY_TYPES = %w[
          section clause part paragraph chapter page title line whole table
          annex figure note list example volume issue time anchor
        ].freeze

        # The cited locality of a term source cross reference: the display
        # text ("clause 3.1.1") splits into the locality type and reference.
        def term_source_localities(text)
          match = /\A(\w+)\s+(\S+)\z/.match(text.to_s.strip) or return []
          type = match[1].downcase
          return [] unless LOCALITY_TYPES.include?(type)

          reference = match[2].gsub(/\A["'“”‘’]+|["'“”‘’]+\z/, "")
          [::Metanorma::Document::Relaton::LocalityStack.new(
            locality: [::Metanorma::Document::Relaton::BibItemLocality.new(
              type: type, reference_from: reference,
            )],
          )]
        end

        def bibitems
          @bibitems ||= {}
        end

        def term_designation(text)
          name = ::Metanorma::Standoc::Document::Terms::TermNameElement.new
          append(name, "#text", text.to_s)
          expression = ::Metanorma::Standoc::Document::Terms::TermExpression.new(
            name: [name],
          )
          ISO::Terms::TermDesignation.new(expression: expression)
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
          section.type = type if type
          section.obligation = obligation.to_s.delete('"') if obligation
          section.inline_header = false if inline_header
          section
        end

        def title_element(text)
          title = C::Inline::TitleWithAnnotationElement.new(
            id: "_#{Metanorma::Utils.random_uuid}",
          )
          append(title, "#text", smart_text(text))
          title
        end

        def attribute_value(node, name)
          if node.respond_to?(:attr)
            value = node.attr(name.to_s)
            return value.to_s unless value.nil?
          end
          return unless node.respond_to?(:attributes) && node.attributes

          entry = Array(node.attributes.entries).find { |item| item.key.to_s == name.to_s }
          entry&.value&.to_s
        end

        # The section title as written: the declarative clause-type table
        # normalizes markup, case, whitespace and a trailing period.
        def section_title(node)
          node.title.to_s.gsub(/<[^<>]+>/, "").strip
        end

        # The clause type of a section, resolved from its authored title
        # through the declarative clause-type declarations (any language
        # the i18n label packs carry); nil is a plain clause.
        def clause_type(node)
          ::Metanorma::Document::ClauseTypes.default.type_for(
            section_title(node), language: document_language
          )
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
          stage = bibdata&.status&.stage
          content = stage.respond_to?(:content) ? stage.content : stage
          content.to_s.to_i
        end

        def boilerplate_agency(bibdata)
          contrib = Array(bibdata&.contributor).find do |c|
            Array(c.role).any? { |r| r.type.to_s == "publisher" }
          end
          abbreviation = contrib&.organization&.abbreviation
          content = abbreviation.respond_to?(:content) ? abbreviation.content : abbreviation
          value = content.to_s.strip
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
          children = node.respond_to?(:children) ? node.children : nil
          Array(children).each { |child| collect_paragraphs(child, out) }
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
          require "htmlentities"
          HTMLEntities.new.decode(text)
        end

        def document_language
          @node&.respond_to?(:attr) ? @node.attr("language") : nil
        end
      end
    end
  end
end
