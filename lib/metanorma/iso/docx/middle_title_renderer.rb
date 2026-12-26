# frozen_string_literal: true

module Metanorma
  module Iso
    module Docx
      # Renders the middle title page — the document title shown on its
      # own page between front matter (roman) and body (arabic).
      #
      # Era C layout:
      #   - MainTitle1 paragraph for title intro + main (or full)
      #   - MainTitle2 paragraph for title part (with optional prefix)
      #
      # Title text is sourced from bibdata.titles (TitleCollection)
      # for the document's language. No hardcoded title strings.
      class MiddleTitleRenderer
        TITLE_SEPARATOR = " — "
        private_constant :TITLE_SEPARATOR

        # The DIS Word stylesheet sets zzSTDTitle to blue.
        DIS_COLOR = "0000FF"

        # Title roles by the type spellings a serialized document carries
        # (the semantic types and their short forms).
        TITLE_TYPES = {
          "intro" => %w[title-intro intro],
          "main" => %w[title-main main],
          "part" => %w[title-part],
          "part-prefix" => %w[title-part-prefix],
          "amendment-prefix" => %w[title-amendment-prefix],
          "amd" => %w[title-amd],
        }.freeze
        private_constant :TITLE_TYPES

        def initialize(resolver:, inline_renderer:, color: nil, language: nil)
          @resolver = resolver
          @inline_renderer = inline_renderer
          @color = color
          @language = language
        end

        def render(model, doc)
          bib = model.bibdata
          return unless bib

          language = title_language(bib)
          return unless language

          render_main(bib, language, doc)
          render_part(bib, language, doc)
          render_amd(bib, language, doc)
        end

        private

        def document_language(bib)
          ::Metanorma::Iso::Document::Language.code(bib, preferred: @language)
            .split(/[-_]/).first
        end

        # The language the title page reads: the document's language when
        # it carries titles, else English, else any language titled.
        def title_language(bib)
          candidates = [document_language(bib), "en"] + Array(bib.title).map(&:language)
          candidates.find { |language| titled?(bib, language) }
        end

        def titled?(bib, language)
          [title_in(bib, language, "intro"), title_in(bib, language, "main")]
            .any? { |text| text && !text.strip.empty? }
        end

        def title_in(bib, language, role)
          types = TITLE_TYPES.fetch(role)
          Array(bib.title).find { |t| t.language == language && types.include?(t.type) }&.content
        end

        def render_main(bib, language, doc)
          text = main_text(bib, language)
          return if text.nil? || text.empty?

          append_title(doc, :main_title1, text)
        end

        def render_part(bib, language, doc)
          text = part_text(bib, language)
          return if text.nil? || text.empty?

          append_title(doc, :main_title2, text)
        end

        def append_title(doc, style_key, text)
          run = Uniword::Builder::RunBuilder.new
          run.text(text)
          run.color(@color) if @color
          para = Uniword::Builder::ParagraphBuilder.new
          para.style = @resolver.paragraph_style(style_key)
          para << run.build
          doc << para
        end

        # Amendment title block: "AMENDMENT 1: <description>" as the
        # middle-title line following the part title. MainTitle2 keeps the
        # title family formatting — neither vendored template defines a
        # zzSTDTitle2 style (metanorma-iso#1728).
        def render_amd(bib, language, doc)
          label = title_in(bib, language, "amendment-prefix").to_s.strip
          description = title_in(bib, language, "amd").to_s.strip
          return if label.empty? && description.empty?

          text = [label, description].reject(&:empty?).join(": ")
          append_title(doc, :main_title2, text)
        end

        def main_text(bib, language)
          parts = []
          parts << title_in(bib, language, "intro")
          parts << title_in(bib, language, "main")
          parts.compact.reject { |text| text.strip.empty? }.join(TITLE_SEPARATOR)
        end

        def part_text(bib, language)
          part_val = title_in(bib, language, "part")
          return nil if part_val.nil? || part_val.strip.empty?

          prefix = title_in(bib, language, "part-prefix").to_s.strip
          return part_val if prefix.empty?

          sep = prefix.end_with?(":") ? " " : ": "
          "#{prefix}#{sep}#{part_val}"
        end
      end
    end
  end
end
