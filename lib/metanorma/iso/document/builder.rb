# frozen_string_literal: true

require "relaton/iso"

module Metanorma
  module Iso
    module Document
      # The ISO document builder: the ISO sections vocabulary (preface,
      # foreword, introduction, scope, normative references, terms and
      # definitions, symbols, annexes) and the ISO bibliographic record as a
      # Relaton ISO item.
      class Builder < ::Metanorma::Document::Builder
        ISO = ::Metanorma::Iso::Document

        # Section titles the flavor recognises as the prescribed clause
        # types, with the synonyms it streamlines to them.
        SECTION_TYPES = {
          "terms and definitions" => %w[
            terms, definitions, symbols and abbreviated terms
            terms, definitions, symbols and abbreviations
            terms, definitions and symbols
            terms, definitions and abbreviations
            terms, definitions and abbreviated terms
            terms and definitions
          ],
          "symbols and abbreviated terms" => %w[
            symbols and abbreviated terms
            symbols
            abbreviated terms
            abbreviations
            symbols and abbreviations
          ],
        }.freeze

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
          title = node.title.to_s.strip
          style = attribute_value(node, "style")
          obligation = attribute_value(node, "obligation") || "normative"

          if style == "appendix" && node.level == 1
            add_annex(root, node, obligation)
          elsif title.casecmp("Foreword").zero?
            add_foreword(root, Array(node.children))
          elsif title.casecmp("Introduction").zero?
            add_introduction(root, node, obligation)
          elsif title.casecmp("Scope").zero?
            append(root.sections, "clause",
                   build_clause(node, type: "scope", obligation: obligation))
          elsif title.downcase.include?("normative references")
            add_references(root, node, normative: true)
          elsif section_type(node) == "terms and definitions"
            append(root.sections, "terms", build_terms(node))
          elsif section_type(node) == "symbols and abbreviated terms"
            append(root.sections, "definitions", build_definitions_section(node))
          elsif title.casecmp("Bibliography").zero?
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
          references.title = title_element(node.title)
          if node.is_a?(CORE::Bibliography)
            Array(node.entries).each do |entry|
              track_refid(entry.anchor_name)
              references.references << bibliography.resolve(entry)
            end
          else
            add_section_content(references, node)
          end
          append(root.bibliography, "references", references)
        end

        def bibliography
          @bibliography ||= ::Metanorma::Document::Builder::Bibliography.new(@converter, @node)
        end

        # The prescribed terms section: the terms and the symbols subsections
        # it holds, or the term entries themselves.
        def build_terms(node)
          terms = ISO::Sections::IsoTermsSection.new
          section_identity(terms, node, obligation: "normative")
          terms.title = title_element(node.title)
          Array(node.children).each_with_index do |child, index|
            if child.is_a?(CORE::SectionElement)
              add_terms_child(terms, child)
            else
              block(terms, child, "document/terms/#{index}")
            end
          end
          terms
        end

        # A subsection of a terms section is a nested terms section when it
        # holds subclauses of its own, a definitions section by its title, a
        # clause when titled as the terms section itself, and a term entry
        # otherwise.
        def add_terms_child(terms, node)
          style = attribute_value(node, "style")
          if style == ".nonterm"
            append(terms, "clause", build_clause(node))
          elsif style == ".terms"
            append(terms, "terms", build_terms(node))
          elsif style == ".boilerplate"
            append(terms, "clause", build_clause(node, type: "boilerplate"))
          elsif section_type(node) == "symbols and abbreviated terms"
            append(terms, "definitions", build_definitions_section(node))
          elsif section_type(node) == "terms and definitions"
            append(terms, "clause", build_clause(node))
          elsif term_contains_subclauses?(node) && style != ".term"
            append(terms, "terms", build_terms(node))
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

        def build_definitions_section(node)
          definitions = ::Metanorma::Standoc::Document::Sections::DefinitionSection.new
          section_identity(definitions, node, type: definitions_type(node),
                                            obligation: "normative")
          definitions.title = title_element(node.title)
          add_section_content(definitions, node)
          definitions
        end

        # Symbols sections are typed by their (unstreamlined) title.
        def definitions_type(node)
          case section_title(node)
          when "symbols" then "symbols"
          when "abbreviated terms", "abbreviations" then "abbreviated_terms"
          end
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
          append(term, "preferred", term_designation(node.title))
          Array(node.children).each_with_index do |child, index|
            next if comment?(child)

            at = "document/term/#{index}"
            if term_note?(child)
              append(term, "termnote", build_termnote(child, at))
            elsif term_source?(child)
              append(term, "source", build_term_source(child, at))
            elsif child.is_a?(CORE::ParagraphBlock)
              append(term, "p", term_paragraph(child, at))
            else
              block(term, child, at)
            end
          end
          term
        end

        # A paragraph of a term entry: a designation or domain macro alone in
        # the paragraph is the designation it names, in place.
        def term_paragraph(node, path)
          paragraph = ISO::Terms::TermParagraph.new(id: id(node, path))
          children = Array(node.children).reject { |child| whitespace_text?(child) }
          macro = children.size == 1 && children.first.is_a?(CORE::TermElement) &&
                    DESIGNATION_MACROS[children.first.format_type.to_s]
          if macro == "domain"
            append(paragraph, "domain",
                   ISO::Terms::TermDomainElement.new(text: children.first.content.to_s))
          elsif macro
            append(paragraph, macro, term_designation(children.first.content.to_s))
          else
            inline_content(paragraph, node, path)
          end
          paragraph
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
            (rest.size == 1 && rest.first.is_a?(CORE::TextContent) &&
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
        # cross-reference's citation text, and the modification is the
        # sentence after the reference, without the separating comma.
        def build_term_source(paragraph, path)
          children = Array(paragraph.children).reject { |child| whitespace_text?(child) }
          reference = children.first
          unsupported(reference, path, "term source concept") unless reference.is_a?(CORE::CrossReferenceElement)

          text = children[1..].grep(CORE::TextContent).map(&:text).join.strip
          text = text.delete_prefix(",").lstrip if text.start_with?(",")
          origin = ::Metanorma::Document::Components::ReferenceElements::Citation.new(
            bibitemid: reference.target,
            type: "inline",
            content: [reference.content.to_s.strip],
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

        def section_title(node)
          node.title.to_s.gsub(/<[^<>]+>/, "").strip.downcase.sub(/\.\z/, "")
        end

        def section_type(node)
          title = section_title(node)
          SECTION_TYPES.each do |type, titles|
            return type if titles.include?(title)
          end
          title
        end
      end
    end
  end
end
