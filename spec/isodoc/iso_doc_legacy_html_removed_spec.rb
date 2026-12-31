require "spec_helper"
require "rubygems/package"
require "tmpdir"

# Phase 1A of the teardown (metanorma/mxg #65): the legacy IsoDoc HTML/CSS
# assets are deleted. HTML output is Metanorma::Iso::Html::Renderer; the
# legacy IsoDoc::HtmlConvert and WordConvert converters are gone from the
# metanorma-core presentation engine.
RSpec.describe "removed legacy IsoDoc HTML and Word stack" do
  let(:root) { File.expand_path("../..", __dir__) }

  it "deletes the legacy lib/isodoc/iso/html assets" do
    expect(File.exist?(File.join(root, "lib/isodoc/iso/html"))).to be(false)
    expect(Dir.glob(File.join(root, "lib/isodoc/iso/**/*.{scss,css,html}")))
      .to be_empty
  end

  it "leaves no legacy HTML stylesheet reference in lib" do
    hits = Dir.glob(File.join(root, "lib/**/*.rb")).select do |f|
      File.read(f, encoding: "UTF-8").match?(
        /html_doc_path|isodoc\/iso\/html|htmlstyle\.scss|isodoc\.scss/,
      )
    end
    expect(hits).to be_empty
  end

  it "no longer defines the legacy HTML and Word converters" do
    expect([defined?(IsoDoc::HtmlConvert), defined?(IsoDoc::WordConvert),
            defined?(Metanorma::Iso::Presentation::WordConvert)]).to all(be_nil)
  end

  it "ships no legacy HTML assets or local assistant context in the built gem" do
    spec = Dir.chdir(root) do
      Gem::Specification.load("metanorma-iso.gemspec")
    end
    expect(spec).not_to be_nil

    Dir.mktmpdir("metanorma-iso-gem-") do |dir|
      archive = File.join(dir, "metanorma-iso.gem")
      Dir.chdir(root) { Gem::Package.build(spec, true, false, archive) }
      packaged = Gem::Package.new(archive).contents

      local = packaged.grep(
        %r{(?:\A|/)(?:AGENTS\.md|CLAUDE\.md|\.codex-context|\.claude|\.codex)(?:/|\z)},
      )
      expect(local).to be_empty,
        "local assistant context is included in the built gem: #{local.join(', ')}"

      legacy = packaged.grep(
        %r{\A(?:lib/isodoc/iso/html/|lib/isodoc/iso/.*\.(?:scss|css)\z|.*\.scss\z)},
      )
      expect(legacy).to be_empty,
        "legacy stylesheets are packaged: #{legacy.join(', ')}"
    end
  end
end
