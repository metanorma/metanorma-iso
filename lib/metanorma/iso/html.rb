# frozen_string_literal: true

require "metanorma/html"

module Metanorma
  module Iso
    # HTML format adapter slice for the ISO flavor: the renderer,
    # registered with the harness from iso/document.rb.
    module Html
      autoload :Renderer, "#{__dir__}/html/renderer"

      # The flavor's full theme directory: theme.yaml, custom.css,
      # assets/ and templates/. The v1 flavor package carries the bundle
      # at data/iso/outputs/theme/ (mxg #34); themes/iso/ is the legacy
      # fallback while the package migrates.
      THEMES_DIR = File.expand_path("themes", __dir__).freeze
      PACKAGE_THEME_DIR =
        File.expand_path("../../../data/iso/outputs/theme", __dir__).freeze
      THEME_DIR = (File.directory?(PACKAGE_THEME_DIR) ?
        PACKAGE_THEME_DIR : File.join(THEMES_DIR, "iso")).freeze
      # The flavor this gem is: a derived flavor's renderer subclass serves
      # ISO documents with its own theme dir, while a taste over ISO
      # resolves to its own theme.
      BASE_FLAVOR = "iso"

      # The ISO flavor owns its presentation theme: register it so
      # metanorma-document resolves Theme.load(:iso) to this gem's copy.
      Metanorma::Html::Theme.register_themes_dir(THEMES_DIR)
    end
  end
end
