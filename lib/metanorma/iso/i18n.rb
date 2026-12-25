require "isodoc/i18n"

module Metanorma
  module Iso
    class I18n < IsoDoc::I18n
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
        f = File.join(__dir__, "i18n", fname)
        File.exist?(f) ? YAML.load_file(f) : {}
      end

      def load_yaml1(lang, script)
        y = iso_load_file("i18n-#{yaml_lang(lang, script)}.yaml")
        y.empty? and return iso_load_file("i18n-en.yaml").deep_merge(super)
        super.deep_merge(y)
      end
    end
  end
end
