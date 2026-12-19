lib = File.expand_path("lib", __dir__)
$LOAD_PATH.unshift(lib) unless $LOAD_PATH.include?(lib)
require "metanorma/iso/version"

Gem::Specification.new do |spec|
  spec.name          = "metanorma-iso"
  spec.version       = Metanorma::Iso::VERSION
  spec.authors       = ["Ribose Inc."]
  spec.email         = ["open.source@ribose.com"]

  spec.summary       = "metanorma-iso lets you write ISO standards " \
                       "in AsciiDoc."
  spec.description   = <<~DESCRIPTION
    metanorma-iso lets you write ISO standards in AsciiDoc syntax.

    This gem is in active development.

    Formerly known as asciidoctor-iso.
  DESCRIPTION

  spec.homepage      = "https://github.com/metanorma/metanorma-iso"
  spec.license       = "BSD-2-Clause"

  spec.bindir        = "exe"
  spec.require_paths = ["lib"]
  spec.executables   = %w[metanorma-iso-validate]
  spec.files         = `git ls-files -z`.split("\x0").reject do |f|
    f.match(%r{^(test|spec|features|bin|.github)/}) \
    || f.match(%r{Rakefile|bin/rspec}) \
    || f == "CLAUDE.md"
  end
  spec.required_ruby_version = Gem::Requirement.new(">= 3.3.0")

  spec.add_dependency "asciidoctor"
  spec.add_dependency "base64"
  spec.add_dependency "base_convert"
  spec.add_dependency "htmlentities"
  spec.add_dependency "html2doc", "~> 1.12.0"
  spec.add_dependency "metanorma", "~> 3.5.54"
  spec.add_dependency "metanorma-plugin-glossarist", "~> 0.5"
  spec.add_dependency "metanorma-plugin-lutaml", "~> 0.7", ">= 0.7.74"
  spec.add_dependency "metanorma-plugin-plantuml", "~> 1.0.0"
  spec.add_dependency "isodoc-i18n"
  # The lutaml umbrella carries lutaml-model 0.12.x (the 0.8 line is retired).
  spec.add_dependency "lutaml", "~> 0.12.20"
  spec.add_dependency "metanorma-document", "~> 0.5.21"
  spec.add_dependency "metanorma-mirror", "~> 1.0"
  spec.add_dependency "mn-requirements"
  spec.add_dependency "mnconvert", "~> 1.14"
  spec.add_dependency "moxml", "~> 0.6.55"
  spec.add_dependency "omml", "~> 0.2.11"
  spec.add_dependency "plurimath"
  spec.add_dependency "pubid", "~> 2.0.3"
  # 3.1.52: the refined inherited-kind composition and the #813 access-date
  # restoration the reconciled relaton_render_spec goldens pin
  spec.add_dependency "relaton", "~> 3.1.30", ">= 3.1.52"
  spec.add_dependency "rubyzip"
  spec.add_dependency "sts", "~> 0.6.15"
  spec.add_dependency "thor"
  spec.add_dependency "tokenizer", "~> 0.3.0"
  spec.add_dependency "unitsdb", "~> 2.2.14"
  spec.add_dependency "uniword", "~> 1.7.6"

  spec.metadata["rubygems_mfa_required"] = "true"
end
