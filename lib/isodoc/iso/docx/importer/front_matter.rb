# frozen_string_literal: true

module IsoDoc
  module Iso
    module Docx
      class Importer
        # Maps the OSD cover, titles and foreword onto the ISO document model.
        class FrontMatter
          Document = Metanorma::Iso::Document
          Metadata = Document::Metadata
          Relaton = Metanorma::Document::Relaton
          Inline = Metanorma::Document::Components::Inline
          Paragraph = Metanorma::Document::Components::Paragraphs::ParagraphBlock

          TITLE_TYPES = [
            ["intro", "title-intro", Metadata::TitleIntro, :title_intro],
            ["main", "title-main", Metadata::TitleMain, :title_main],
            ["compl", "title-part", Metadata::TitlePart, :title_part],
            ["full", "main", Metadata::TitleFull, :title_full],
          ].freeze

          LANGUAGE_SUFFIX = /\(([a-z]{2,3}|[efr])\)\z/i
          LEGACY_LANGUAGES = { "e" => "en", "f" => "fr", "r" => "ru" }.freeze
          EDITION_ORDINALS = {
            "en" => %w[first second third fourth fifth sixth seventh eighth ninth tenth],
            "fr" => %w[première deuxième troisième quatrième cinquième sixième septième huitième neuvième dixième],
          }.freeze

          FRONT_STYLES = %i[
            cover_large cover_meta cover_title cover_subtitle main_title1 main_title2
            foreword foreword_text
          ].freeze

          def initialize(reader)
            @reader = reader
            @paragraphs = Hash.new { |styles, style| styles[style] = [] }
            mapping = DocxStyleMapping.new(template: :dis)
            styles = FRONT_STYLES.to_h { |key| [mapping.paragraph_style(key), key] }
            reader.each_paragraph do |style, text|
              key = styles[style]
              @paragraphs[key] << text if key
            end
          end

          def build
            Document::Root.new(bibdata: bibliography, preface: preface)
          end

          private

          def bibliography
            Metadata::IsoBibliographicItem.new(
              type: "standard", doc_identifier: identifiers,
              language: [Metadata::LanguageElement.new(value: language)],
              edition: editions, date: dates, version: version
            ).tap { |bibdata| assign_titles(bibdata) }
          end

          def identifiers
            reference = cover_reference&.sub(LANGUAGE_SUFFIX, "")&.rstrip
            return [] if reference.to_s.empty?

            [Metadata::DocIdentifier.new(type: "ISO", primary: true,
                                         value: reference)]
          end

          def cover_reference
            @paragraphs[:cover_large].first
          end

          def language
            code = cover_reference.to_s[LANGUAGE_SUFFIX, 1]&.downcase || "en"
            LEGACY_LANGUAGES.fetch(code, code)
          end

          def editions
            text = @paragraphs[:cover_meta].find { |line| /\b[ée]dition\b/i.match?(line) }
            return [] unless text

            number = edition_number(text)
            localized = Relaton::Edition.new(content: text, language: language)
            return [localized] unless number

            [Relaton::Edition.new(content: number.to_s), localized]
          end

          def edition_number(text)
            digits = text[/\d+/]
            return digits.to_i if digits

            word = text.downcase[/\A[[:alpha:]]+/]
            return 2 if language == "fr" && word == "seconde"

            index = EDITION_ORDINALS.fetch(language, []).index(word)
            index + 1 if index
          end

          def dates
            published = @paragraphs[:cover_meta].find { |line| /\A\d{4}-\d{2}(?:-\d{2})?\z/.match?(line) }
            core = @reader.core
            [
              date("published", published),
              date("created", core&.created&.value),
              date("updated", core&.modified&.value),
            ].compact
          end

          def date(type, value)
            return if value.to_s.empty?

            Relaton::BibliographicDate.new(type: type, on: Relaton::DateTime.new(content: value.to_s))
          end

          def version
            revision = @paragraphs[:cover_meta].filter_map { |line| line[/\ADate:\s*(\d{4}-\d{2}-\d{2})\z/i, 1] }.first
            Relaton::VersionInfo.new(revision_date: revision) if revision
          end

          def assign_titles(bibdata)
            localized = Metadata::IsoLocalizedTitle.new(language: language)
            items = TITLE_TYPES.zip(cover_titles).filter_map do |(name, type, klass, slot), fallback|
              title = build_title(name, type, klass, fallback)
              localized.public_send("#{slot}=", title) if title
              title
            end
            bibdata.titles = items
            bibdata.titles.per_language = [localized] unless items.empty?
          end

          def build_title(name, type, klass, fallback)
            text = @reader.custom_title(name)
            text = fallback.to_s if text.empty?
            klass.new(_type: type, language: language, value: text) unless text.empty?
          end

          def cover_titles
            main = @paragraphs[:main_title1].first || @paragraphs[:cover_title].first
            part = @paragraphs[:main_title2].first || @paragraphs[:cover_subtitle].first
            intro, main, inline_part = split_main_title(main)
            part = (part || inline_part)&.sub(/\APart(?:ie)?[[:space:]]+\S+?:[[:space:]]*/i, "")
            full = [intro, main, part].compact.join(" — ")
            full = @reader.core&.title.to_s.strip if full.empty?
            [intro, main, part, full]
          end

          def split_main_title(text)
            parts = text.to_s.split("—", 3).map(&:strip).reject(&:empty?)
            parts.size > 1 ? parts : [nil, parts.first]
          end

          def preface
            heading = @paragraphs[:foreword].first
            paragraphs = @paragraphs[:foreword_text].map { |text| Paragraph.new(text: [text]) }
            return if heading.nil? && paragraphs.empty?

            title = Inline::TitleWithAnnotationElement.new(text: [heading]) if heading
            foreword = Document::Sections::IsoForewordSection.new(title: title, paragraphs: paragraphs)
            Document::Sections::IsoPreface.new(foreword: [foreword])
          end
        end
      end
    end
  end
end
