# frozen_string_literal: true

require "stringio"
require "metanorma/iso/i18n"

module Metanorma
  module Iso
    module Html
      # Renders ISO documents to HTML: the ISO-specific cover page,
      # boilerplate, foreword, annex formatting, and ISO term entries,
      # on top of the harness's Standoc renderer. Registered with the
      # harness (Metanorma::Html.register_flavor) from iso/document.rb.
      # Renders IsoDocument components to HTML.
      # Extends StandardRenderer with ISO-specific cover page, boilerplate,
      # foreword, introduction, annex formatting, and ISO term entries.
      class Renderer < Metanorma::Html::StandardRenderer
        # --- Flavor theme wiring ---

        # Per-class flavor theme dir: each renderer subclass declares its
        # own — ISO's renderer reads this gem's themes/iso; a derived
        # flavor declares its gem's dir, or leaves it unset to resolve
        # through the theme registry at the flavor's current canonical
        # home. Deliberately a class-level ivar: subclasses do NOT
        # inherit ISO's dir (the hardwired constant this replaces sent
        # every derived flavor — m3aawg surfaced it — to ISO's theme).
        @theme_dir = THEME_DIR

        class << self
          attr_accessor :theme_dir
        end

        # The flavor's own theme dir, loaded through the same
        # Theme.from_theme_dir path the harness's theme_override seam uses
        # (BaseRenderer#load_theme_override): ISO rendering reads this
        # gem's theme.yaml + custom.css + assets/ + templates/ directly
        # and never falls back to the engine's data/themes copies. An
        # explicit `theme:` passed to Generator.generate still wins.
        #
        # A taste over ISO (dsa, icc, jcgm, ...) renders through this class
        # but resolves to its own flavor: it loads that flavor's theme from
        # the registry, so it gets its own CSS root and publisher name. The
        # class's own dir serves only documents of the flavor it belongs to
        # (or no resolvable flavor at all). A taste whose theme cannot load
        # (its parent theme lives in a flavor gem that is not installed,
        # e.g. oiml-cs extends oiml) falls back to the class's own dir, as
        # before, rather than aborting the HTML conversion.
        def resolve_theme
          return load_theme_override(@theme_override) if @theme_override

          dir = self.class.theme_dir
          flavor = flavor_name
          if dir && own_theme_dir?(dir, flavor)
            return Metanorma::Html::Theme.from_theme_dir(dir)
          end

          load_flavor_theme(flavor, dir)
        end

        # Whether the class's theme dir serves the document: ISO's own dir
        # serves ISO documents (and documents of no resolvable flavor); a
        # derived flavor's dir — declared on its renderer subclass — serves
        # those same documents rendered through the subclass. A taste over
        # ISO (dsa, icc, ...) resolves to its own theme instead.
        def own_theme_dir?(dir, flavor)
          flavor.nil? || flavor.to_s == File.basename(dir) ||
            flavor.to_s == BASE_FLAVOR
        end

        def load_flavor_theme(flavor, fallback_dir)
          Metanorma::Html::Theme.load(flavor)
        rescue ArgumentError => e
          raise unless fallback_dir

          warn "[metanorma-iso] HTML theme for #{flavor} not loadable " \
               "(#{e.message}); using #{File.basename(fallback_dir)} theme"
          Metanorma::Html::Theme.from_theme_dir(fallback_dir)
        end

        # --- Public hooks for flavor customization ---

        register_render "Metanorma::Iso::Document::Root", :render_document
        register_render "Metanorma::Iso::Document::Sections::IsoPreface",
                        :render_preface
        register_render "Metanorma::Iso::Document::Sections::IsoSections",
                        :render_sections
        register_render "Metanorma::Iso::Document::Sections::IsoClauseSection",
                        :render_clause
        register_render "Metanorma::Iso::Document::Sections::IsoAnnexSection",
                        :render_annex
        register_render "Metanorma::Iso::Document::Sections::IsoTermsSection",
                        :render_terms_section
        register_render "Metanorma::Iso::Document::Sections::IsoForewordSection",
                        :render_foreword
        register_render "Metanorma::Iso::Document::Sections::IsoAbstractSection",
                        :render_abstract
        register_render "Metanorma::Iso::Document::Terms::IsoTerm", :render_term
        register_render "Metanorma::Iso::Document::Terms::TermNote", :render_term_note
        register_render "Metanorma::Iso::Document::Terms::TermExample",
                        :render_term_example
        register_render "Metanorma::Iso::Document::Boilerplate", :render_boilerplate

        register_inline_render "Metanorma::Iso::Document::Terms::TermOrigin",
                               :render_term_origin

        def render_term_origin(element)
          text = extract_text_value(element)
          return nil unless text

          render_liquid("_inline_span.html.liquid", {
                          "attrs" => " class=\"term-source\"",
                          "content" => escape_html(text),
                        })
        end

# --- The bibliographic record: the Relaton ISO item ---

def docidentifier_content(bibdata, type)
  Array(bibdata.docidentifier).find { |d| d.type == type }&.content
end

def title_in(bibdata, language, type)
  return nil unless bibdata

  Array(bibdata.title).find do |title|
    title.type == type && title.language == language
  end&.content
end

# A language's display title: its full ("main") title, else its
# components joined as the titlepage reads them; nil when the document
# has no title in that language.
def display_title_in(bibdata, language)
  main = title_in(bibdata, language, "main")
  return main if main && !main.empty?

  parts = [title_in(bibdata, language, "title-intro"),
           title_in(bibdata, language, "title-main"),
           title_in(bibdata, language, "title-part")].compact
  parts.empty? ? nil : parts.join(" — ")
end

# The title the page shows: in the document's language, else English,
# else the document's full title in any language.
def extract_display_title(bibdata)
  own_language = @document ? language : "en"
  display_title_in(bibdata, own_language) ||
    display_title_in(bibdata, "en") ||
    Array(bibdata&.title).find { |t| t.type == "main" }&.content
end

def extract_stage(bibdata)
  stage = Metanorma::Iso::Document::Stage.of(bibdata)&.content.to_s.strip
  stage.empty? ? nil : stage
end

# ISO unpublished stages are 00-59 (front_id: /^[0-5]/).
def cover_draft_stage?(bibdata)
  /^[0-5]/.match?(extract_stage(bibdata).to_s)
end

def stage_abbreviation(bibdata)
  Metanorma::Iso::Document::Stage.of(bibdata)&.abbreviation.to_s
end

def extract_doctype(bibdata)
  Metanorma::Iso::Document::Doctype.code(bibdata)
end

# --- Top-level document rendering ---

def render_document(doc, **_opts)
  parts = []
  # The engine's front matter slots (cover, titlepage, intro and the
  # boilerplate placement), so a flavor theme's templates apply.
  parts << render_front_matter(doc)

  parts << (render(doc.preface) || "") if doc.preface
  parts << (render_doc_title(doc) || "")

  all_items = collect_document_children(doc)
  all_items.each do |node|
    next if node.is_a?(String)
    next if is_title_element?(node, doc.sections)

    parts << (render(node) || "")
  end

  # The index follows the bibliography, as in the legacy HTML.
  parts << (render(doc.indexsect) || "") if doc.indexsect
  parts << (render(doc.colophon) || "") if doc.colophon
  parts << (render_footnotes_section || "")

  render_liquid("_main_content.html.liquid", {
                  "content" => parts.join,
                })
end

# --- Cover page ---

def render_coverpage(doc)
  bibdata = doc.bibdata
  return "" unless bibdata

  logos = publisher_logos_html(doc) || []
  doctype = extract_doctype(bibdata)
  # The cover looks titles up by language ("en", "fr"). A document whose
  # only title is in another language must still show its title.
  title_text = display_title_in(bibdata, "en") ||
               display_title_in(bibdata, Array(bibdata.language).first) ||
               Array(bibdata.title).find { |t| t.type == "main" }&.content
  title_fr = display_title_in(bibdata, "fr")
  # Amendments carry their own title line ("AMENDMENT 1: …") under
  # each language's title on the isodoc titlepage.
  title_text = [title_text, amendment_title_line(bibdata, "en")].compact.join(" ")
  title_fr = [title_fr, amendment_title_line(bibdata, "fr")].compact.join(" ")

  # titlepage parity: the "<abbr> stage" cover line is draft-only —
  # a published document (stage 60 and above) carries no stage line.
  stage_text = if cover_draft_stage?(bibdata)
                 abbr = stage_abbreviation(bibdata)
                 abbr.empty? ? extract_stage(bibdata) : "#{abbr} stage"
               end

  render_liquid("_standard_cover.html.liquid", {
                  "publisher_logos" => logos,
                  "cover" => cover_facts(bibdata),
                  "doctype" => doctype,
                  "title" => title_text,
                  "title_fr" => title_fr,
                  "stage" => stage_text,
                })
end

# The cover identity facts the cover template reads, from the
# Relaton item.
def cover_facts(bibdata)
  {
    "tc_docnumber" => Array(bibdata.docidentifier)
                             .select { |d| d.type == "iso-tc" }.map(&:content),
    "docnumber_undated" => docidentifier_content(bibdata, "iso-undated"),
    "draftinfo" => draft_info(bibdata),
    "edition_display" => edition_display(bibdata),
    "revdate" => revision_date(bibdata),
    "editorialgroup" => committee_chain(bibdata),
    "secretariat" => secretariat(bibdata),
    "stage_abbreviation" => stage_abbreviation(bibdata),
    "ics" => Array(bibdata.ext&.ics).map(&:code).join(", "),
    "ext" => bibdata.ext,
  }
end

# " (draft <draft>, <revdate>)": the version's draft value, with the
# revision date when it differs from the draft.
def draft_info(bibdata)
  draft = draft_value(bibdata)
  return nil if draft.nil?

  info = " (#{draft_label(bibdata)} #{draft}"
  revdate = revision_date(bibdata).to_s
  info += ", #{revdate}" if !revdate.empty? && revdate != draft
  "#{info})"
end

# The "draft" word is the document language's label.
def draft_label(bibdata)
  lang = Array(bibdata.language).first || "en"
  Metanorma::Iso::I18n.new(lang, "Latn").get["draft_label"] || "draft"
rescue StandardError
  "draft"
end

def draft_value(bibdata)
  version = Array(bibdata.version).first
  draft = version&.draft
  draft = version&.content if draft.nil? || draft.to_s.empty?
  draft.nil? || draft.to_s.empty? ? nil : draft.to_s
end

# isodoc parity: the cover "Date:" is the version revision-date,
# else the "updated" date.
def revision_date(bibdata)
  revision = Array(bibdata.version).first&.revision_date
  return revision unless revision.nil? || revision.to_s.empty?

  updated = Array(bibdata.date).find { |d| d.type == "updated" }
  updated && (updated.at || updated.from).to_s
end

# isodoc renders edition verbatim when spelled out; falls back to an
# ordinal for numeric-only editions.
def edition_display(bibdata)
  Metanorma::Iso::Document::Edition.display(bibdata)
end

# The committee chain ("TC 34/SC 4/WG 4") of the committee
# contributors' subdivisions.
def committee_chain(bibdata)
  parts = Array(bibdata.contributor).filter_map do |contributor|
    next unless Array(contributor.role).any? { |role| Array(role.description).map(&:content).include?("committee") }

    Array(contributor.organization&.subdivision).filter_map do |sub|
      identifiers = Array(sub.identifier)
      (identifiers.find { |i| i.type == "full" } || identifiers.first)&.content
    end
  end.flatten
  parts.empty? ? nil : parts.join("/")
end

def secretariat(bibdata)
  Array(bibdata.contributor).each do |contributor|
    next unless Array(contributor.role).any? { |role| Array(role.description).map(&:content).include?("secretariat") }

    Array(contributor.organization&.subdivision).each do |sub|
      next unless sub.type.to_s == "secretariat"

      name = Array(sub.name).map(&:content).join
      return name unless name.empty?
    end
  end
  nil
end

def amendment_title_line(bibdata, language)
  amd = title_in(bibdata, language, "title-amd").to_s.strip
  return nil if amd.empty?

  prefix = title_in(bibdata, language, "title-amendment-prefix").to_s
  prefix.empty? ? amd : "#{prefix}: #{amd}"
end

def render_doc_title(doc)
  bibdata = doc.bibdata
  return nil unless bibdata

  title = display_title_in(bibdata, @document ? language : "en") ||
    display_title_in(bibdata, "en")
  return nil if title.nil? || title.empty?

  render_liquid("_standard_doc_title.html.liquid", {
                  "title" => title,
                  "title_html" => nil,
                })
end

        def render_boilerplate_section(doc)
          return nil unless doc.boilerplate

          content = render(doc.boilerplate)
          render_liquid("_prefatory_section.html.liquid", {
                          "content" => content,
                        })
        end

        def render_foreword(fw, level: 1, **_opts)
          attrs = element_attrs(id: safe_attr(fw, :id))
          title = safe_attr(fw, :fmt_title) || safe_attr(fw, :title)
          parts = []
          if title
            fw_id = safe_attr(fw, :id)
            title_content = render_mixed_inline(title)
            register_toc_entry(id: fw_id, level: level,
                               text: extract_plain_text(title))
            parts << render_liquid("_heading.html.liquid", {
                                     "tag" => "h1",
                                     "class_attr" => " class=\"foreword-title\"",
                                     "content" => title_content,
                                   })
          end
          parts << (render_ordered_content(fw) || "")
          render_liquid("_element.html.liquid", "tag" => "div",
                                                "extra_attrs" => attrs, "content" => parts.join)
        end

        def render_abstract(section, level: 1, **_opts)
          attrs = element_attrs(id: safe_attr(section, :id))
          title = safe_attr(section, :fmt_title) || safe_attr(section, :title)
          parts = []
          if title
            sec_id = safe_attr(section, :id)
            title_content = render_mixed_inline(title)
            register_toc_entry(id: sec_id, level: level,
                               text: extract_plain_text(title))
            parts << render_liquid("_heading.html.liquid", {
                                     "tag" => "h1",
                                     "class_attr" => " class=\"intro-title\"",
                                     "content" => title_content,
                                   })
          end
          parts << (render_ordered_content(section) || "")
          render_liquid("_element.html.liquid", "tag" => "div",
                                                "extra_attrs" => attrs, "content" => parts.join)
        end

        # --- Main sections rendering ---

        def render_sections(sections, **_opts)
          children = collect_ordered_children(sections)
          parts = []
          children.each do |node|
            next if node.is_a?(String)
            next if is_title_element?(node, sections)

            parts << (render(node, level: 1) || "")
          end
          parts.join
        end

        # --- Clause rendering ---

        def render_clause(clause, level: 1, **_opts)
          attrs = element_attrs(id: safe_attr(clause, :id))
          title = render_title(clause, level)
          content = render_ordered_content(clause, level)
          render_liquid("_element.html.liquid", "tag" => "div",
                                                "extra_attrs" => attrs, "content" => "#{title}#{content}")
        end

        # --- Annex rendering ---

        def render_annex(annex, level: 1, **_opts)
          attrs = element_attrs(id: safe_attr(annex, :id), class: "section-sub")
          title = render_annex_title(annex, level)
          content = render_ordered_content(annex, level)
          render_liquid("_element.html.liquid", "tag" => "div",
                                                "extra_attrs" => attrs, "content" => "#{title}#{content}")
        end

        def render_annex_title(annex, level)
          title_element = safe_attr(annex, :fmt_title) || safe_attr(annex, :title)
          return nil unless title_element

          annex_id = safe_attr(annex, :id)
          title_content = render_mixed_inline(title_element)
          register_toc_entry(id: annex_id, level: level,
                             text: extract_plain_text(title_element))

          h = "h#{[[level, 6].min, 1].max}"
          render_liquid("_heading.html.liquid", {
                          "tag" => h,
                          "class_attr" => " class=\"annex-title\"",
                          "content" => title_content,
                        })
        end

        # --- Terms section rendering ---

        def render_terms_section(terms, level: 1, **_opts)
          attrs = element_attrs(id: safe_attr(terms, :id))
          title = render_title(terms, level)
          content = render_ordered_content(terms, level)
          render_liquid("_element.html.liquid", "tag" => "div",
                                                "extra_attrs" => attrs, "content" => "#{title}#{content}")
        end

        # --- ISO Term rendering ---

        def render_term_designation(designation, type)
          css_class = type == "deprecated" ? "term-deprecated" : "term-name"
          name = extract_designation_name(designation)
          inner = if name
                    escape_html(name)
                  else
                    render_mixed_inline(designation) || ""
                  end

          dfn_content = render_liquid("_element.html.liquid",
                                      { "tag" => "dfn", "extra_attrs" => "",
                                        "content" => inner })
          b_content = render_liquid("_element.html.liquid",
                                    { "tag" => "b", "extra_attrs" => "",
                                      "content" => dfn_content })

          if type == "deprecated"
            b_content = render_liquid("_element.html.liquid",
                                      { "tag" => "del", "extra_attrs" => "",
                                        "content" => b_content })
          end

          render_liquid("_element.html.liquid", {
                          "tag" => "p",
                          "extra_attrs" => " class=\"#{css_class}\" style=\"text-align:left;\"",
                          "content" => b_content,
                        })
        end

        def extract_designation_name(designation)
          expr = designation.expression
          if expr.is_a?(Metanorma::Iso::Document::Terms::TermExpression) && expr.name
            names = Array(expr.name)
            text = names.map { |n| extract_name_text(n) }.join
            return text unless text.strip.empty?
          end

          texts = safe_attr(designation, :text)
          if texts
            joined = texts.is_a?(Array) ? texts.join : texts.to_s
            return joined unless joined.strip.empty?
          end

          nil
        end

        def extract_name_text(name_el)
          return name_el.to_s unless name_el.is_a?(Lutaml::Model::Serializable)

          texts = safe_attr(name_el, :text)
          if texts
            joined = texts.is_a?(Array) ? texts.join : texts.to_s
            return joined unless joined.strip.empty?
          end

          ""
        end

        def render_term_definition(definition)
          return nil unless definition

          parts = []
          rendered = false

          vd = safe_attr(definition,
                         :verbal_definition) || safe_attr(definition,
                                                          :verbalexpression)
          if vd
            vd_p = safe_attr(vd, :p) || safe_attr(vd, :paragraph)
            vd_p&.each { |para| parts << (render_paragraph(para) || "") }
            vd.ul&.each { |ul| parts << (render_unordered_list(ul) || "") }
            vd.ol&.each { |ol| parts << (render_ordered_list(ol) || "") }
            rendered = true
          end

          p_children = safe_attr(definition, :p)
          if !rendered && p_children && !p_children.empty?
            p_children.each { |para| parts << (render_paragraph(para) || "") }
            rendered = true
          end

          unless rendered
            parts << (render_ordered_content(definition) || "")
          end
          parts.join
        end

        # --- Boilerplate rendering ---

        def render_boilerplate(boilerplate, **_opts)
          return nil unless boilerplate
          # The engine's front matter passes the document, not its boilerplate.
          return render_boilerplate_section(boilerplate) if boilerplate.respond_to?(:boilerplate)

          parts = []
          parts << (render_boilerplate_items(boilerplate.copyright_statement) || "")
          parts << (render_boilerplate_items(boilerplate.license_statement) || "")
          parts << (render_boilerplate_items(boilerplate.legal_statement) || "")
          parts << (render_boilerplate_items(boilerplate.feedback_statement) || "")
          parts << (render_boilerplate_items(boilerplate.clause) || "")

          render_liquid("_boilerplate.html.liquid", content: parts.join)
        end

        def render_boilerplate_items(items)
          return nil unless items

          Array(items).filter_map { |item| render_boilerplate_clause(item) }.join
        end

        def render_boilerplate_clause(item)
          return nil unless item
          return nil unless item.is_a?(Lutaml::Model::Serializable)

          inner = safe_attr(item, :subsection)
          targets = if inner && !Array(inner).empty?
                      Array(inner)
                    else
                      [item]
                    end

          targets.filter_map do |section|
            render_boilerplate_clause_content(section)
          end.join
        end

        def render_boilerplate_clause_content(section)
          fmt_title = safe_attr(section, :fmt_title)
          parts = []
          # The copyright statement's title ("COPYRIGHT PROTECTED DOCUMENT")
          # is visible text in the native render — headings are the one
          # boilerplate child that must not be skipped. Rendered directly
          # (not through render_title) so it stays out of the TOC.
          title = safe_attr(section, :fmt_title) || safe_attr(section, :title)
          if title && !Array(title).empty?
            parts << render_liquid("_heading.html.liquid", tag: "h1",
                                                           class_attr: "",
                                                           content: render_mixed_inline(title))
          end
          section.each_mixed_content do |child|
            next if child.is_a?(String)
            next if is_title_element?(child, section)
            next if child.equal?(fmt_title)

            parts << (render(child) || "")
          end
          parts.join
        end

        # --- Helpers ---

        def render_title(section, level)
          title_element = safe_attr(section,
                                    :fmt_title) || safe_attr(section, :title)
          return nil unless title_element

          section_id = safe_attr(section, :id)
          title_content = render_mixed_inline(title_element)
          if safe_attr(section, :inline_header) == true
            return render_liquid("_inline_span.html.liquid",
                                 attrs: ' class="inline-header"',
                                 content: "<b>#{title_content}</b>")
          end

          register_toc_entry(id: section_id, level: level,
                             text: extract_plain_text(title_element))

          h = "h#{[[level, 6].min, 1].max}"
          render_liquid("_heading.html.liquid", tag: h, class_attr: "",
                                                content: title_content)
        end

        def collect_document_children(doc)
          items = []

          if doc.sections
            section_children = collect_ordered_children(doc.sections)
            title_rendered = !render_doc_title(doc).to_s.empty?
            section_children.reject! do |node|
              next false unless node.is_a?(Metanorma::Document::Components::Paragraphs::ParagraphBlock)

              title_rendered && title_paragraph?(node)
            end
            items.concat(section_children)
          end

          doc.bibliography&.references&.each { |r| items << r }
          # A bibliography can group its reference lists in clauses
          # (JIS: bibliography > clause > references).
          doc.bibliography&.clause&.each { |c| items << c }
          doc.annex&.each { |a| items << a }

          items.compact!
          sort_by_displayorder(items)
        end

        def title_paragraph?(node)
          safe_attr(node, :class_attr).to_s.start_with?("zzSTDTitle")
        end

        def publisher_logos_html(_doc)
          # Cover marks resolve through the shared records engine: the slot
          # draws exactly the (use × style) combos the theme's logo_slots
          # declare, every style emitted as a tagged span for CSS to select.
          # Misses skip the slot with a typed diagnostic.
          publisher_logo_spans(slot: "cover", height: 48,
                               span_class: "cover-logo")
        end
      end 
    end
  end
end
