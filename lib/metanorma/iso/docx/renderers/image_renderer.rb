# frozen_string_literal: true

require "metanorma/image"

module Metanorma
  module Iso
    module Docx
      module Renderers
        # Renders a block-level Image element.
        #
        # Style selection is delegated to StyleResolver, which picks:
        #   - FigureGraphic when inside a figure zone (per DIS 15926)
        #   - Dimension50/75/100 for standalone images by width ratio
        #
        # ImageRenderer is also reused by FigureRenderer as a callable
        # (#call) so figure-attached images get the correct style without
        # FigureRenderer needing file-system awareness.
        class ImageRenderer
          include Base
          include ModelUtils

          def render(image, doc)
            src = image.source
            return render_image_fallback(doc, image.alt, src) unless src

            path = resolve_image_source(src)
            return render_image_fallback(doc, image.alt, src) unless path

            render_image_with_path(image, doc, src, path)
          rescue StandardError
            render_image_fallback(doc, image.alt, src)
          end

          def render_image_with_path(image, doc, _src, path)
            width, height = resolved_image_dimensions(path, image.width, image.height)
            para = build_paragraph(image_paragraph_style(width))
            add_run_to_paragraph(para, @inline_renderer.doc, path,
                                 width: width,
                                 height: height,
                                 alt_text: image.alt)
            doc << para
          end

          alias call render

          private

          # Maximum image dimension in EMU (~4.2"). The DIS template's
          # page is 11906 twips wide (A4) with 851 twip margins on each
          # side; body width ≈ 6.5M EMU. Cap to 6M EMU so images don't
          # overflow the page.
          AUTO_MAX_DIM_EMU = 6_000_000
          private_constant :AUTO_MAX_DIM_EMU

          # Metanorma's unitless image sizes are pixels. A single explicit
          # dimension scales both axes by the same factor.
          def resolved_image_dimensions(path, src_width, src_height)
            size = Metanorma::Image::Size.new(
              Metanorma::Image::Size.parse_emu(src_width),
              Metanorma::Image::Size.parse_emu(src_height),
              unit: :emu,
            )
            return size.to_a if size.complete?

            pixels = Metanorma::Image.dimensions(path)
            return size.to_a unless pixels &&
              pixels.width.to_i.positive? && pixels.height.to_i.positive?

            intrinsic = pixels.to_emu(rounding: :round)
            filled = size.empty? ? intrinsic : size.fill(intrinsic, rounding: :round)
            filled.fit_within(AUTO_MAX_DIM_EMU, AUTO_MAX_DIM_EMU,
                              rounding: :truncate).to_a
          end

          def image_paragraph_style(width)
            @resolver.image_paragraph_style(width_percentage(width))
          end

          def width_percentage(width)
            return nil unless width.is_a?(Numeric) && width.positive?

            body_width = @context.body_width
            return nil unless body_width&.positive?

            (width.to_f / body_width * 100).round
          end

          def resolve_image_source(src)
            return extract_data_uri_to_tempfile(src) if data_uri?(src)
            return src if File.exist?(src)

            nil
          end

          def data_uri?(src)
            src.to_s.start_with?("data:")
          end

          def add_run_to_paragraph(para, doc, path, attributes)
            run = Uniword::Builder::ImageBuilder.create_run(doc, path,
                                                            **attributes)
            para << run
          end

          def render_image_fallback(doc, alt, src)
            para = build_unstyled_paragraph
            para << (alt || "[Image: #{File.basename(src.to_s)}]")
            doc << para
          end
        end
      end
    end
  end
end
