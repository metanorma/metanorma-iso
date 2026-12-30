require "isodoc/i18n"

module Metanorma
  module Iso
    class I18n < IsoDoc::I18n
      # The ISO i18n tables carried by the flavor package
      # (data/iso/i18n, mxg #21/#34), with the legacy lib copy as the
      # migration fallback.
      PACKAGE_I18N_DIR =
        File.expand_path("../../../data/iso/i18n", __dir__).freeze
      LEGACY_I18N_DIR = File.join(__dir__, "i18n").freeze
      I18N_DIR = (File.directory?(PACKAGE_I18N_DIR) ?
        PACKAGE_I18N_DIR : LEGACY_I18N_DIR).freeze

      # The ISO i18n pack this gem carries for a language: the language
      # code itself for the packaged ones, script-qualified for Chinese
      # (only zh-Hans ships). Every other language carries no ISO pack --
      # {load_yaml1} falls back to the shared engine's pack for it.
      # Declared here because the base class copies that carry it (the
      # archived isodoc and metanorma's folded lib) are shadowed by the
      # isodoc/i18n require-name collision in flavour bundles.
      def yaml_lang(lang, script)
        case lang
        when "en", "fr", "ru", "de", "ja"
          lang
        when "zh"
          script ? "#{lang}-#{script}" : "zh-Hans"
        end
      end

      # name iso_load_file instead of load_file
      # so that child flavours cannot inherit it and override it
      def iso_load_file(fname)
        f = File.join(I18N_DIR, fname)
        File.exist?(f) ? YAML.load_file(f) : {}
      end

      def load_yaml1(lang, script)
        tag = yaml_lang(lang, script)
        unless tag
          return iso_load_file("i18n-en.yaml").deep_merge(shared_pack(lang, script))
        end

        super.deep_merge(iso_load_file("i18n-#{tag}.yaml"))
      end

      private

      # The shared engine's pack for a language this gem ships no ISO
      # pack for. The base load_yaml1 resolves its pack tag through its
      # own {yaml_lang}; called via super that lookup would dispatch back
      # to this class's ISO-only mapping (nil for such a language), so
      # resolve the tag with the base implementation and load the pack
      # as the base does (merging an "inherits" base layer).
      def shared_pack(lang, script)
        tag = IsoDoc::I18n.instance_method(:yaml_lang)
          .bind_call(self, lang, script) || "en"
        pack = load_yaml2(tag)
        base_tag = pack.delete("inherits")
        return pack unless base_tag

        strip_binding_from_layer(load_yaml2(base_tag)).deep_merge(pack)
      end
    end
  end
end
