# coding: utf-8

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

  spec.add_dependency "isodoc", "~> 3.7", ">= 3.7.21" # bibdata.* in Word headers (isodoc#917)
  spec.add_dependency "metanorma-document", "~> 0.5.17" # the shared STS engine; 0.5.17 = fn-spacing + xref-label fixes (metanorma-document#202)
  spec.add_dependency "metanorma-standoc", ">= 3.4.2" # relaxed until standoc#1232 releases
  spec.add_dependency "mnconvert", "~> 1.14"
  spec.add_dependency "pubid", "~> 2.0.3"
  spec.add_dependency "sts", "~> 0.6.15"
  spec.add_dependency "tokenizer", "~> 0.3.0"
  spec.add_dependency "unitsdb", "~> 2.2.14"
  spec.add_dependency "uniword", "~> 1.7.6"

  # Bundled-gem successor required directly by lib code: docx/model_utils.rb
  # uses base64. Ruby 4 warns on undeclared bundled gems and pruned bundles
  # would fail (epic metanorma/metanorma#669).
  spec.add_dependency "base64"

  spec.add_development_dependency "benchmark"
  spec.add_development_dependency "canon" #, "= 0.2.3"
  spec.add_development_dependency "debug"
  spec.add_development_dependency "guard", "~> 2.14"
  spec.add_development_dependency "guard-rspec", "~> 4.7"
  spec.add_development_dependency "iev", "~> 0.3.0"
  spec.add_development_dependency "openssl"
  spec.add_development_dependency "rake", "~> 13.0"
  spec.add_development_dependency "rspec", "~> 3.6"
  spec.add_development_dependency "rubocop", "~> 1"
  spec.add_development_dependency "rubocop-performance"
  spec.add_development_dependency "sassc-embedded", "~> 1"
  spec.add_development_dependency "simplecov", "~> 0.15"
  spec.add_development_dependency "timecop", "~> 0.9"
  spec.add_development_dependency "webmock"
  spec.metadata["rubygems_mfa_required"] = "true"
end
