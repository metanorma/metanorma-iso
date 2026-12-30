# frozen_string_literal: true

require "bundler/setup"
require "metanorma/document"
require "metanorma-iso"
require "metanorma/iso/document"
require "metanorma/iso/html"
require_relative "../../../support/moxml_trees"
require "tmpdir"
require "fileutils"

RSpec.describe Metanorma::Iso::Html::Renderer do
  let(:themes_dir) { File.expand_path("../../../../lib/metanorma/iso/themes", __dir__) }
  let(:package_theme_dir) do
    File.expand_path("../../../../data/iso/outputs/theme", __dir__)
  end
  let(:theme_dir) { Metanorma::Iso::Html::THEME_DIR }

  it "points THEME_DIR at the flavor package theme bundle" do
    expect(theme_dir).to eq(package_theme_dir)
  end

  it "carries the theme.yaml of the full theme dir" do
    expect(File.file?(File.join(theme_dir, "theme.yaml"))).to be(true)
  end

  it "carries custom.css of the full theme dir" do
    expect(File.file?(File.join(theme_dir, "custom.css"))).to be(true)
  end

  it "carries the assets/ of the full theme dir" do
    expect(File.directory?(File.join(theme_dir, "assets"))).to be(true)
  end

  it "carries the templates/ of the full theme dir" do
    expect(File.directory?(File.join(theme_dir, "templates"))).to be(true)
  end

  it "loads via the harness's theme-dir override path" do
    theme = Metanorma::Html::Theme.from_theme_dir(theme_dir)
    expect(theme.theme_dir).to eq(theme_dir)
  end

  it "carries the ISO logo asset as a real file" do
    theme = Metanorma::Html::Theme.from_theme_dir(theme_dir)
    expect(File.file?(theme.resolve_asset("iso-logo.svg"))).to be(true)
  end

  it "resolves the flavor's templates from the gem dir" do
    theme = Metanorma::Html::Theme.from_theme_dir(theme_dir)
    expect(theme.resolve_template("index.html.liquid"))
      .to eq(File.join(theme_dir, "templates", "index.html.liquid"))
  end

  it "defaults the renderer to the flavor theme dir" do
    expect(described_class.new.resolve_theme.theme_dir).to eq(theme_dir)
  end

  it "defaults the renderer away from the engine's data/themes copies" do
    engine_dir = File.expand_path(
      File.join(Metanorma::Html::Theme::THEMES_DIR, "iso"),
    )
    expect(described_class.new.resolve_theme.theme_dir).not_to eq(engine_dir)
  end

  # The iso#1928 wiring hardwired THEME_DIR as a constant, which resolves
  # lexically to ISO's dir inside every subclass: a derived flavor
  # (m3aawg surfaced it, iso#1918/#158) rendered with ISO's theme. The
  # dir is a per-class attribute now — subclasses do not inherit it.
  it "declares the flavor theme dir on the renderer class" do
    expect(described_class.theme_dir).to eq(theme_dir)
  end

  it "does not inherit the theme dir into subclasses" do
    derived = Class.new(described_class)
    expect(derived.theme_dir).to be_nil
  end

  it "resolves declared subclasses to their own dir" do
    own_dir = File.join(themes_dir, "iso-legacy")
    derived = Class.new(described_class)
    derived.theme_dir = own_dir

    expect(derived.new.resolve_theme.theme_dir).to eq(own_dir)
  end

  it "leaves the parent class's resolution untouched by subclass declarations" do
    own_dir = File.join(themes_dir, "iso-legacy")
    derived = Class.new(described_class)
    derived.theme_dir = own_dir

    expect(described_class.new.resolve_theme.theme_dir).to eq(theme_dir)
  end

  it "undeclared subclasses resolve through the theme registry" do
    derived = Class.new(described_class)
    renderer = derived.new
    allow(renderer).to receive(:flavor_name).and_return("iso-legacy")

    expect(renderer.resolve_theme.theme_dir)
      .to eq(File.join(themes_dir, "iso-legacy"))
  end

  # metanorma#1710: a taste over ISO (dsa, icc, jcgm, ...) renders through
  # this class; it must get its own theme, not ISO's dir.
  context "when the document resolves to a taste over ISO" do
    let(:taste_dir) { File.join(Dir.mktmpdir, "dsa") }

    before do
      FileUtils.mkdir_p(taste_dir)
      File.write(File.join(taste_dir, "theme.yaml"),
                 "extends: iso\npublisher_name: Danish Standards\n")
      Metanorma::Html::Theme.register_theme_dir(taste_dir)
    end

    after do
      Metanorma::Html::Theme.single_theme_dirs.delete(taste_dir)
      FileUtils.rm_rf(File.dirname(taste_dir))
    end

    it "loads the taste's own theme through the registry" do
      renderer = described_class.new
      allow(renderer).to receive(:flavor_name).and_return(:dsa)

      expect(renderer.resolve_theme.theme_dir).to eq(taste_dir)
    end

    it "carries the taste's own publisher name" do
      renderer = described_class.new
      allow(renderer).to receive(:flavor_name).and_return(:dsa)

      expect(renderer.resolve_theme.publisher_name).to eq("Danish Standards")
    end

    it "loads the taste's theme in a subclass that declares its own dir" do
      derived = Class.new(described_class)
      derived.theme_dir = File.join(themes_dir, "iso-legacy")
      renderer = derived.new
      allow(renderer).to receive(:flavor_name).and_return(:dsa)

      expect(renderer.resolve_theme.theme_dir).to eq(taste_dir)
    end
  end

  # QA: oiml-cs extends oiml, which only exists when metanorma-oiml is
  # installed; Theme.load raised and aborted the whole HTML conversion.
  context "when the taste's parent theme is not installed" do
    let(:taste_dir) { File.join(Dir.mktmpdir, "orphan-taste") }

    before do
      FileUtils.mkdir_p(taste_dir)
      File.write(File.join(taste_dir, "theme.yaml"),
                 "extends: no-such-parent\npublisher_name: Orphan\n")
      Metanorma::Html::Theme.register_theme_dir(taste_dir)
    end

    after do
      Metanorma::Html::Theme.single_theme_dirs.delete(taste_dir)
      FileUtils.rm_rf(File.dirname(taste_dir))
    end

    it "falls back to the gem's own theme instead of raising" do
      renderer = described_class.new
      allow(renderer).to receive(:flavor_name).and_return(:"orphan-taste")

      expect { renderer.resolve_theme }.to output(/orphan-taste/).to_stderr
    end

    it "resolves the fallback to the gem's own dir" do
      renderer = described_class.new
      allow(renderer).to receive_messages(flavor_name: :"orphan-taste",
                                          warn: nil)

      expect(renderer.resolve_theme.theme_dir).to eq(theme_dir)
    end
  end

  it "falls back to the gem's own dir for a flavor with no theme" do
    renderer = described_class.new
    allow(renderer).to receive_messages(flavor_name: :"no-such-flavor",
                                        warn: nil)

    expect(renderer.resolve_theme.theme_dir).to eq(theme_dir)
  end

  it "keeps the gem's own dir for an ISO document" do
    renderer = described_class.new
    allow(renderer).to receive(:flavor_name).and_return(:iso)

    expect(renderer.resolve_theme.theme_dir).to eq(theme_dir)
  end

  it "keeps a declared subclass dir for its own flavor's documents" do
    derived = Class.new(described_class)
    derived.theme_dir = File.join(themes_dir, "iso-legacy")
    renderer = derived.new
    allow(renderer).to receive(:flavor_name).and_return(:"iso-legacy")

    expect(renderer.resolve_theme.theme_dir).to eq(derived.theme_dir)
  end

  %w[iso iso-legacy].each do |name|
    it "resolves the ISO cover logo in the #{name} theme" do
      theme = Metanorma::Html::Theme.from_theme_dir(File.join(themes_dir, name))
      file = theme.logo_file(publisher: "ISO", use: "cover", style: "color-light")
      expect(file).to eq("iso-logo.svg").and(satisfy { |logo|
        File.file?(theme.resolve_logo_asset(logo))
      })
    end
  end

  context "when rendering an ISO document" do
    let(:document) do
      Metanorma::Iso::Document::Root.from_xml(<<~XML)
        <metanorma xmlns="https://www.metanorma.org/ns/iso" type="presentation">
          <bibdata type="standard">
            <title language="en">ISO logo example</title>
            <docidentifier type="ISO">ISO 123</docidentifier>
            <language>en</language>
          </bibdata>
          <sections/>
        </metanorma>
      XML
    end

    %w[iso iso-legacy].each do |name|
      context "with the #{name} theme" do
        let(:page) do
          theme = Metanorma::Html::Theme.from_theme_dir(File.join(themes_dir, name))
          moxml_html(Metanorma::Html::Generator.generate(document, theme: theme))
        end

        # Moxml's HTML parser puts <svg> in the SVG namespace, so a CSS
        # type selector does not match it — read the logo child by name.
        def logo_svg(node)
          node&.children&.find { |child| child.name == "svg" }
        end

        it "renders the ISO logo on the cover" do
          selector = 'span.cover-logo.cover-logo-color-light[aria-label="ISO logo"]'
          expect(logo_svg(page.at_css(selector))&.[]("height")).to eq("48")
        end

        it "renders the ISO logo in the header" do
          selector = 'header span.brand-logo.brand-logo-color-light[aria-label="ISO logo"]'
          expect(logo_svg(page.at_css(selector))&.[]("height")).to eq("26")
        end
      end
    end
  end
end
