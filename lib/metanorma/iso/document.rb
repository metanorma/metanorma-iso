# frozen_string_literal: true

# Full ISO document load path: models + alias + register substitutions
# + flavor-table registration. Downstream flavors that only need the
# model classes should require metanorma/iso/document/models instead.
require_relative "document/models"

module Metanorma
  module Iso
    module Document
      # Builds the ISO document model from the parsed source document.
      autoload :Builder, "metanorma/iso/document/builder"

      # The ISO label-style profile carried by the flavor package
      # (data/iso/ladl, mxg #21/#34), with the legacy lib copy as fallback.
      LEGACY_LABEL_STYLE =
        File.expand_path("label_style.lml", __dir__).freeze
      PACKAGE_LABEL_STYLE =
        File.expand_path("../../../data/iso/ladl/label_style.lml", __dir__).freeze
      LABEL_STYLE = (File.file?(PACKAGE_LABEL_STYLE) ?
        PACKAGE_LABEL_STYLE : LEGACY_LABEL_STYLE).freeze
    end
  end
end

require "metanorma/iso/registers"
Metanorma::Iso::Registers.setup

# OCP adoption: ONE registration in the metanorma-core flavor table —
# model root, processor, pubid, and per-format renderers. Re-basing to
# another renderer is a change to this entry only.
require "metanorma-core"
require "metanorma/iso/html"
require "metanorma/iso/mirror"
Metanorma::Iso::MirrorRegistration.register!

Metanorma::Core::Flavors.register(Metanorma::Core::Flavor.new(
                                    name: :iso,
                                    gem: "metanorma-iso",
                                    model_root: Metanorma::Iso::Document::Root,
                                    processor: defined?(Metanorma::Iso::Processor) ? Metanorma::Iso::Processor : nil,
                                    pubid_module: :"Pubid::Iso",
                                    label_style: Metanorma::Iso::Document::LABEL_STYLE,
                                    renderers: { html: Metanorma::Iso::Html::Renderer },
                                    # The collection renderers pin :isodoc
                                    # per call (collection/util/util.rb,
                                    # collection/manifest/manifest.rb) until
                                    # the document engine covers the
                                    # collection surface.
                                    html_engine: :document,
                                  ))

# Mark alias as deprecated AFTER setup so the register's own reference
# doesn't trip the warning.
module Metanorma
  deprecate_constant :IsoDocument
end
