require "relaton/render"

module Metanorma
  module Iso
    #
    # The ISO flavor's citation renderer: an extension of the
    # relaton-render General facade carrying this gem's CitationStyle
    # instance. Supersedes the liquid template stack this gem carried
    # under lib/relaton/render, which subclassed relaton-render 1.x
    # internals that the 3.0.0.pre engine no longer ships -- and which
    # gave this gem files under relaton-render's own load paths.
    #
    class CitationStyle < ::Relaton::Render::General
      STYLE_PATH = File.join(__dir__, "iso-style.yml")

      def initialize(options = {})
        super
        options = deep_symbolize(options)
        @renderer_opts[:style] = options[:style] || STYLE_PATH
        @renderer = ::Relaton::Render::Iso690::Renderer.new(**@renderer_opts)
      end
    end
  end
end
