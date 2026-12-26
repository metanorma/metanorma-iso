# frozen_string_literal: true

require "metanorma/iso/i18n"

module Metanorma
  module Iso
    module Docx
      # Renders the cover page from the document model's bibdata.
      #
      # The cover page appears as the first page of the DOCX and includes:
      #   - Document identifier (with stage/draft)
      #   - Reference number of working document (iso-tc identifier)
      #   - Date
      #   - Reference number of project (iso-undated identifier + draft)
      #   - Committee identification (approval group) or TC/SC/WG reference
      #   - Secretariat
      #   - Edition information
      #   - Main title and title part
      #   - Second-language subtitle
      #   - Stage label
      #
      # All data comes from the model's bibdata attribute — no hardcoded text.
      class CoverRenderer
        include ModelUtils

        STAGE_LABELS = {
          0 => "PWI stage", 10 => "NP stage", 20 => "WD stage",
          30 => "CD stage", 40 => "DIS stage", 50 => "FDIS stage",
          60 => "IS stage",
        }.freeze

        def initialize(resolver, context)
          @resolver = resolver
          @context = context
        end

        # Stages below DIS (PWI, NP, WD, CD) use the compact classic cover
        # (the simple template); DIS and later use the labelled DIS cover.
        FIRST_LABELLED_STAGE = 40

        def render(bibdata, doc)
          return unless bibdata

          if early_stage?(bibdata)
            render_early_stage(bibdata, doc)
          else
            render_labelled(bibdata, doc)
          end
        end

        private

        # Compact cover of the WD/CD template: standalone document number,
        # full identifier with draft date, committee reference, edition,
        # date, one-paragraph title, then the stage badge.
        def render_early_stage(bibdata, doc)
          [doc_number(bibdata), early_project_identifier(bibdata),
           early_committee(bibdata), secretariat_line(bibdata),
           edition_text(bibdata), date_text(bibdata)].each do |line|
            render_cover_line(doc, line) if line && !line.empty?
          end
          render_cover_title(doc, full_title(bibdata))
          render_cover_subtitle(doc, amendment_title(bibdata))
          render_cover_line(doc, "")
          render_cover_line(doc, stage_label(bibdata))
          render_cover_line(doc, "")
        end

        def render_labelled(bibdata, doc)
          render_cover_large(doc, identifier_with_language(bibdata))
          render_cover_line(doc, working_document_number(bibdata))
          render_cover_line(doc, date_text(bibdata))
          render_cover_line(doc, project_number(bibdata))
          render_cover_line(doc, committee_identification(bibdata) ||
                                   committee_reference(bibdata))
          render_cover_line(doc, secretariat_line(bibdata))
          render_cover_line(doc, edition_text(bibdata))
          render_cover_line(doc, "")
          render_cover_title(doc, main_title(bibdata))
          render_cover_subtitle(doc, subtitle(bibdata))
          render_cover_subtitle(doc, amendment_title(bibdata))
          render_translated_subtitle(doc, bibdata)
          render_cover_line(doc, "")
          render_cover_line(doc, stage_label(bibdata))
        end

        def early_stage?(bib)
          stage = extract_stage_number(bib)
          !stage.nil? && stage < FIRST_LABELLED_STAGE
        end

        # "ISO/CD 17301-1 (draft 2016-05-01)": the undated identifier plus
        # the draft suffix, falling back to the primary identifier.
        def early_project_identifier(bib)
          id = docidentifier_of_type(bib, "iso-undated")
          return doc_identifier(bib) unless id

          "#{id}#{draft_info(bib)}"
        end

        def early_committee(bib)
          committee_reference(bib) ||
            approval_group_identifiers(bib).join(" and ").then do |ids|
              ids.empty? ? nil : ids
            end
        end

        # Main title and part title as one paragraph, em-dash separated.
        def full_title(bib)
          parts = [main_title(bib), subtitle(bib)].compact.reject(&:empty?)
          parts.join(" — ") unless parts.empty?
        end

        def render_cover_line(doc, text)
          para = Uniword::Builder::ParagraphBuilder.new
          para.style = @resolver.paragraph_style(:cover_meta)
          para << text.to_s
          doc << para
        end

        def render_cover_large(doc, text)
          return if text.nil? || text.empty?

          para = Uniword::Builder::ParagraphBuilder.new
          para.style = @resolver.paragraph_style(:cover_large)
          para << text
          doc << para
        end

        def render_cover_title(doc, title_text)
          return if title_text.nil? || title_text.empty?

          para = Uniword::Builder::ParagraphBuilder.new
          para.style = @resolver.paragraph_style(:cover_title)
          para << title_text
          doc << para
        end

        def render_cover_subtitle(doc, subtitle_text)
          return if subtitle_text.nil? || subtitle_text.empty?

          para = Uniword::Builder::ParagraphBuilder.new
          para.style = @resolver.paragraph_style(:cover_subtitle)
          para << subtitle_text
          doc << para
        end


        def render_translation(doc, text)
          return if text.nil? || text.empty?

          para = Uniword::Builder::ParagraphBuilder.new
          para.style = @resolver.paragraph_style(:cover_meta)
          para << Uniword::Builder::RunBuilder.new.text(text).italic
          doc << para
        end

        # "Reference number of working document: 29166" — the ISO-tc
        # docidentifier carried on DIS/FDIS covers (zzCover).
        def working_document_number(bib)
          id = docidentifier_of_type(bib, "iso-tc")
          return nil unless id

          "Reference number of working document: #{id}"
        end

        # "Reference number of project: ISO/FDTR 29166 (draft 2011-12)" —
        # the undated project identifier plus the draft suffix. Falls back
        # to the bare document number for documents without the iso-undated
        # identifier (early-stage covers).
        def project_number(bib)
          id = docidentifier_of_type(bib, "iso-undated")
          return doc_number(bib) unless id

          "Reference number of project: #{id}#{draft_info(bib)}"
        end

        # "Committee identification: JTC 1/SC 34" — the full identifiers of
        # the approval group (authorizer committee subdivisions).
        def committee_identification(bib)
          ids = approval_group_identifiers(bib)
          return nil if ids.empty?

          "Committee identification: #{ids.join(' and ')}"
        end

        # "Secretariat: SAC" — the name of the secretariat subdivision on
        # the author/secretariat contributor.
        def secretariat_line(bib)
          name = secretariat_name(bib)
          return nil unless name

          "Secretariat: #{name}"
        end


        # ── The bibliographic record: the Relaton ISO item ──

        def docidentifier_of_type(bib, type)
          Array(bib.docidentifier).find { |d| d.type == type }&.content
        end

        def primary_identifier(bib)
          identifiers = Array(bib.docidentifier)
          identifiers.find(&:primary) || identifiers.first
        end

        def doc_number(bib)
          number = bib.docnumber
          return number if number && !number.to_s.empty?

          primary_identifier(bib)&.content&.match(/(\d+)/)&.[](1)
        end

        def doc_identifier(bib)
          id_text = primary_identifier(bib)&.content
          return nil if id_text.nil? || id_text.empty?

          draft_date = draft_date(bib)
          id_text + (draft_date ? " (#{draft_word(bib)} #{draft_date})" : "")
        end

        # Cover-large line: primary identifier with language tag, e.g.
        # "ISO/DIS 15926-100(en)". Matches the DIS 15926 reference DOCX
        # zzCoverlarge paragraph.
        def identifier_with_language(bib)
          id_text = primary_identifier(bib)&.content
          return nil if id_text.nil? || id_text.empty?

          lang = language_code(bib)
          lang ? "#{id_text}(#{lang})" : id_text
        end

        def language_code(bib)
          ::Metanorma::Iso::Document::Language.code(bib, preferred: @context.language)
        end

        def document_language(bib)
          language_code(bib)
        end

        # Classic draftinfo: " (draft <draft>)". The version carries the
        # draft value, or the revision date when it carries none.
        def draft_info(bib)
          draft = draft_value(bib)
          draft ? " (#{draft_word(bib)} #{draft})" : nil
        end

        # The "draft" word is the document language's label.
        def draft_word(bib)
          Metanorma::Iso::I18n.new(document_language(bib), "Latn").get["draft_label"] || "draft"
        rescue StandardError
          "draft"
        end

        def draft_value(bib)
          version = Array(bib.version).first
          draft = version&.draft
          draft = version&.content if draft.nil? || draft.to_s.empty?
          draft = version&.revision_date if draft.nil? || draft.to_s.empty?
          draft.nil? || draft.to_s.empty? ? nil : draft.to_s
        end

        def draft_date(bib)
          # An empty updated date must not mask a usable publication date.
          dates = Array(bib.date).select { |d| !(d.at || d.from).to_s.empty? }
          date = dates.find { |d| d.type == "updated" } || dates.find { |d| d.type == "published" } || dates.first
          return nil unless date

          (date.at || date.from).to_s
        end

        def date_text(bib)
          date = draft_date(bib)
          date ? "Date: #{date}" : nil
        end

        # The document's committees: the committee contributors' subdivisions.
        def committee_subdivisions(bib)
          subdivisions_of(bib) { |contributor| committee_contributor?(contributor) }
        end

        # The approval group: the authorizer committee contributors' subdivisions.
        def approval_group_subdivisions(bib)
          subdivisions_of(bib) do |contributor|
            roles(contributor).any? { |role| role.type.to_s == "authorizer" } &&
              committee_contributor?(contributor)
          end
        end

        def subdivisions_of(bib)
          contributors(bib).filter_map do |contributor|
            next unless yield contributor

            Array(contributor.organization&.subdivision)
          end.flatten
        end

        def committee_contributor?(contributor)
          roles(contributor).any? { |role| role_descriptions(role).include?("committee") }
        end

        # A subdivision's "full" identifier stands for the whole committee
        # chain (TC/SC/WG); without one, each subdivision's identifier is
        # one part of the chain.
        def committee_identifiers(subdivisions)
          full = subdivisions.filter_map do |subdivision|
            identifiers = Array(subdivision.identifier)
            identifiers.find { |i| i.type.to_s == "full" }&.content
          end
          return full.uniq unless full.empty?

          subdivisions.filter_map { |subdivision| Array(subdivision.identifier).first&.content }.uniq
        end

        def committee_reference(bib)
          parts = committee_identifiers(committee_subdivisions(bib))
          parts.empty? ? nil : parts.join("/")
        end

        # "Committee identification: JTC 1/SC 34" — the full identifiers of
        # the approval group (authorizer committee subdivisions).
        def approval_group_identifiers(bib)
          committee_identifiers(approval_group_subdivisions(bib))
        end

        def secretariat_name(bib)
          contributors(bib).each do |contributor|
            next unless roles(contributor).any? { |role| role_descriptions(role).include?("secretariat") }

            Array(contributor.organization&.subdivision).each do |sub|
              next unless sub.type.to_s.casecmp("secretariat").zero?

              text = Array(sub.name).map(&:content).join
              return text unless text.empty?
            end
          end
          nil
        end

        def contributors(bib)
          Array(bib.contributor)
        end

        def roles(contributor)
          Array(contributor.role)
        end

        def role_descriptions(role)
          Array(role.description).map(&:content)
        end

        # ── Titles: the title components in a language ──

        def title_component(bib, language, type)
          Array(bib.title).find do |title|
            title.type == type && (language.nil? || title.language == language)
          end&.content
        end

        def title_component_in_document_language(bib, type)
          title_component(bib, document_language(bib), type)
        end

        def main_title(bib)
          parts = [title_component_in_document_language(bib, "title-intro"),
                   title_component_in_document_language(bib, "title-main") ||
                     title_component_in_document_language(bib, "main")]
          parts.compact.empty? ? nil : parts.compact.join(" — ")
        end

        def subtitle(bib)
          subtitle_in(bib, document_language(bib))
        end

        def subtitle_in(bib, language)
          part = title_component(bib, language, "title-part")
          return nil if part.nil? || part.empty?

          prefix = title_component(bib, language, "title-part-prefix").to_s.strip
          return part if prefix.empty?

          "#{prefix}#{prefix.end_with?(":") ? " " : ": "}#{part}"
        end

        def amendment_title(bib, language = document_language(bib))
          description = title_component(bib, language, "title-amd")
          return nil unless description

          [title_component(bib, language, "title-amendment-prefix"), description].compact.join(": ")
        end

        def has_amendment_title?(bib, language)
          !title_component(bib, language, "title-amd").nil?
        end

        # Second-language subtitle: the classic chain renders the document
        # title in the other ISO language (FR for EN documents, EN for FR)
        # as an italic cover line under the main title (docsubtitle).
        def render_translated_subtitle(doc, bib)
          language = document_language(bib) == "fr" ? "en" : "fr"
          return unless Array(bib.title).any? { |title| title.language == language }

          parts = [title_component(bib, language, "title-intro"),
                   title_component(bib, language, "title-main") || title_component(bib, language, "main"),
                   subtitle_in(bib, language)].compact
          render_translation(doc, parts.join(" — ")) unless parts.empty?
          render_translation(doc, amendment_title(bib, language)) if has_amendment_title?(bib, language)
        end

        # ── Stage and edition ──

        def stage_label(bib)
          stage_num = extract_stage_number(bib)
          return nil unless stage_num

          STAGE_LABELS[stage_num / 10 * 10]
        end

        def extract_stage_number(bib)
          stage = ::Metanorma::Iso::Document::Stage.of(bib)&.content.to_s.strip
          stage.empty? ? nil : stage.to_i
        end

        # The edition as the document names it ("Second edition"); a bare
        # edition number becomes its ordinal.
        def edition_text(bib)
          ::Metanorma::Iso::Document::Edition.display(bib)
        end
      end
    end
  end
end
