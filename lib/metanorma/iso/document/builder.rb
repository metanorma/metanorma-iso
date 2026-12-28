# frozen_string_literal: true

require "relaton/iso"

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
              add_references(root, node, normative: false)
            end
          end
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
          if normative && references.references.empty? &&
              Array(references.subsections).empty?
            append(references, "p",
                   paragraph(
                     CORE::ParagraphBlock.new(
                       content: document_label("norm_empty_pref").to_s
                     ),
                     "document/references/empty"
                   ))
          end
          if !normative && sort_biblio?
            references.references = sort_references(references.references)
          end
          append(root.bibliography, "references", references)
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
            bibitems[entry.anchor_name.to_s] = item
            item
          end
        end

        # The legacy bibliography renderer applies the typography smart format
        # to the record's text nodes.
        def smartformat_item(item)
          Array(item.title).each do |title|
            content = title.content
            next unless content.is_a?(String)

            formatted = Metanorma::Utils.smartformat(content)
            title.content = formatted unless formatted == content
          end
          item
        end

        ISO_PUBLISHER_SORT = [
          { abbrev: "ISO",
            name: "International Organization for Standardization", rank: 1 },
          { abbrev: "IEC",
            name: "International Electrotechnical Commission", rank: 2 },
        ].freeze

        SKIP_DOCID_TYPES = %w[DOI doi ISSN issn ISBN isbn].freeze

        def sort_biblio?
          @node&.attr("sort-biblio") != "false"
        end

        def sort_references(references)
          references.sort_by { |item| bibliography_sort_key(item) }
        end

        # The ISO bibliography sort key (legacy `sort_biblio_key`): publisher
        # class, second publisher, identifier type, docnumber, part, id,
        # title.
        def bibliography_sort_key(item)
          pubclass = publisher_sort_rank(item)
          second = publisher_sort_second(item)
          num = item.docnumber.to_s
          num = nil if num.empty?
          id = reference_identifier(item)
          metaid = identifier_of_type(item, "metanorma")
          abbrid = metaid unless metaid.to_s.match?(/\A\[\d+\]\z/)
          partid = id&.content.to_s[/\d-(\d+)/, 1]
          title = reference_title(item)
          "#{pubclass} :: #{second} :: #{id&.type} :: " \
            "#{num.nil? ? abbrid : format('%09d', num.to_i)} :: " \
            "#{format('%09d', partid.to_i)} :: #{id&.content} :: #{title}"
        end

        def publisher_sort_rank(item)
          entry = publisher_sort_match(item)
          return entry[:rank] if entry

          maxrank = ISO_PUBLISHER_SORT.map { |e| e[:rank] }.max
          standards_reference?(item) ? maxrank + 1 : maxrank + 2
        end

        def publisher_sort_match(item)
          orgs = publisher_organizations(item)
          ISO_PUBLISHER_SORT.sort_by { |e| e[:rank] }.find do |entry|
            orgs.any? { |org| publisher_org_match?(org, entry) }
          end
        end

        def publisher_sort_second(item)
          entry = publisher_sort_match(item) or return ""
          publisher_organizations(item)
            .reject { |org| publisher_org_match?(org, entry) }
            .filter_map do |org|
              (org.abbreviation&.content || Array(org.name).first&.content)
                &.to_s&.strip
            end.reject(&:empty?).min || ""
        end

        def publisher_organizations(item)
          Array(item.contributor).select do |contributor|
            Array(contributor.role).any? { |role| role.type.to_s == "publisher" }
          end.filter_map(&:organization)
        end

        def publisher_org_match?(org, entry)
          abbr = org.abbreviation&.content&.to_s&.strip
          name = Array(org.name).first&.content&.to_s&.strip
          names = Array(entry[:name]).map { |n| n.to_s.strip }.reject(&:empty?)
          (!entry[:abbrev].to_s.empty? && abbr&.casecmp?(entry[:abbrev])) ||
            (!name.to_s.empty? && names.include?(name))
        end

        # Whether a reference is a standards reference: a typed docidentifier
        # outside the DOI/ISSN/ISBN/metanorma classes, or an untyped one.
        def standards_reference?(item)
          Array(item.docidentifier).any? do |docid|
            type = docid.type.to_s
            if type.empty?
              true
            else
              !SKIP_DOCID_TYPES.include?(type) && type != "metanorma" &&
                !type.match?(/\A(?:ISSN|ISBN|issn|isbn)\./)
            end
          end
        end

        def reference_identifier(item)
          docids = Array(item.docidentifier)
          docids.find(&:primary) ||
            docids.find do |docid|
              type = docid.type.to_s
              !type.empty? &&
                !SKIP_DOCID_TYPES.include?(type) && type != "metanorma" &&
                !type.match?(/\A(?:ISSN|ISBN|issn|isbn)\./)
            end
        end

        def identifier_of_type(item, type)
          docid = Array(item.docidentifier).find { |d| d.type.to_s == type }
          docid&.content&.to_s
        end

        def reference_title(item)
          titles = Array(item.title)
          main = titles.find { |t| t.type.to_s == "main" } ||
            titles.first
          main&.content&.to_s || item.formattedref&.content&.to_s
        end

        # The prescribed terms section. A terms section holding nested terms
        # sections and no term entry of its own is the outer terms clause
        # (legacy `terms_terms_cleanup` renames <terms>[terms][not(term)]
        # to <clause type="terms">).
        def add_terms(root, node)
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
          insert_terms_boilerplate(terms) if terms_entries?(node)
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

        # A term entry in its source form: the preferred designation from the
        # title, then the entry's blocks as written — the designation and
        # domain macros in their own paragraphs, the definition paragraphs
        # and other definition blocks, the notes to entry and the term
        # sources.
        def build_term(node)
          term = ISO::Terms::IsoTerm.new(id: "_#{Metanorma::Utils.random_uuid}")
          term.anchor = unique_anchor("term", node.title.to_s)
          append(term, "preferred", term_designation(node.title))
          Array(node.children).each_with_index do |child, index|
            next if comment?(child)

            at = "document/term/#{index}"
            if term_note?(child)
              append(term, "termnote", build_termnote(child, at))
            elsif term_source?(child)
              append(term, "source", build_term_source(child, at))
            elsif child.is_a?(CORE::ParagraphBlock)
              term_paragraph_block(term, child, at)
            else
              block(term, child, at)
            end
          end
          term
        end

        # A paragraph of a term entry: a designation or domain macro alone in
        # the paragraph is the designation it names, lifted onto the term; a
        # definition paragraph becomes the term's definition.
        def term_paragraph_block(term, node, path)
          children = Array(node.children).reject { |child| whitespace_text?(child) }
          macro = children.size == 1 && children.first.is_a?(CORE::TermElement) &&
                    DESIGNATION_MACROS[children.first.format_type.to_s]
          if macro == "domain"
            append(term, "domain",
                   ISO::Terms::TermDomainElement.new(text: children.first.content.to_s))
          elsif macro
            append(term, macro, term_designation(children.first.content.to_s))
          else
            append(term, "definition", build_term_definition(node, path))
          end
        end

        def build_term_definition(node, path)
          definition = ISO::Terms::TermDefinition.new(
            id: "_#{Metanorma::Utils.random_uuid}"
          )
          verbal = ISO::Terms::VerbalDefinition.new(
            id: "_#{Metanorma::Utils.random_uuid}"
          )
          append(verbal, "p", paragraph(node, "#{path}/p", authored: false))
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
            citeas: term_source_citeas(reference.target),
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
        def term_source_citeas(bibitemid)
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

          [::Metanorma::Document::Relaton::LocalityStack.new(
            locality: [::Metanorma::Document::Relaton::BibItemLocality.new(
              type: type, reference_from: match[2],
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
          append(title, "#text", text.to_s)
          title
        end

        def attribute_value(node, name)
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

        def document_language
          @node&.respond_to?(:attr) ? @node.attr("language") : nil
        end
      end
    end
  end
end
