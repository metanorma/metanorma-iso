# frozen_string_literal: true

require "bundler/setup"
require "metanorma/document"
require "metanorma-iso"
require "metanorma/iso/document"
require "metanorma/iso/html"
require "nokogiri"

RSpec.describe Metanorma::Iso::Html::Renderer do
  let(:themes_dir) { File.expand_path("../../../../lib/metanorma/iso/themes", __dir__) }
  let(:theme_dir) { Metanorma::Iso::Html::THEME_DIR }

  it "points THEME_DIR at this gem's themes/iso copy" do
    expect(theme_dir).to eq(File.join(themes_dir, "iso"))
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

  # A taste rendered straight through the ISO renderer, without
  # metanorma's DocumentHtmlConverter passing its theme (metanorma#1710).
  context "when the document resolves to another flavor" do
    let(:renderer) { described_class.new }

    it "loads that flavor's registered theme" do
      allow(renderer).to receive(:flavor_name).and_return(:"iso-legacy")

      expect(renderer.resolve_theme.theme_dir)
        .to eq(File.join(themes_dir, "iso-legacy"))
    end

    it "keeps the ISO theme dir when that flavor has no theme" do
      allow(renderer).to receive(:flavor_name).and_return(:"no-such-taste")

      expect(renderer.resolve_theme.theme_dir).to eq(theme_dir)
    end

    it "keeps the ISO theme dir for ISO documents" do
      allow(renderer).to receive(:flavor_name).and_return(:iso)

      expect(renderer.resolve_theme.theme_dir).to eq(theme_dir)
    end

    # oiml-cs is registered, but its theme.yaml extends oiml, which lives
    # in the consumer-declared metanorma-oiml gem: Theme.load raises.
    context "when that flavor's registered theme cannot load" do
      before do
        allow(renderer).to receive(:flavor_name).and_return(:"oiml-cs")
        allow(Metanorma::Html::Theme).to receive(:available_theme_names)
          .and_return(%w[iso oiml-cs])
        allow(Metanorma::Html::Theme).to receive(:load).and_call_original
        allow(Metanorma::Html::Theme).to receive(:load).with("oiml-cs")
          .and_raise(ArgumentError, "Unknown HTML theme: oiml")
        allow(renderer).to receive(:warn)
      end

      it "falls back to the ISO theme dir" do
        expect(renderer.resolve_theme.theme_dir).to eq(theme_dir)
      end

      it "warns naming the flavor and the error" do
        renderer.resolve_theme
        expect(renderer).to have_received(:warn)
          .with(/oiml-cs.*Unknown HTML theme: oiml/)
      end
    end

    context "with a subclass that declares its own dir" do
      let(:own_dir) { File.join(themes_dir, "iso-legacy") }
      let(:renderer) do
        Class.new(described_class).tap { |klass| klass.theme_dir = own_dir }.new
      end

      before do
        allow(renderer).to receive(:flavor_name).and_return(:dsa)
        allow(Metanorma::Html::Theme).to receive(:available_theme_names)
          .and_return(%w[dsa])
      end

      it "keeps that dir" do
        expect(renderer.resolve_theme.theme_dir).to eq(own_dir)
      end
    end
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
          Nokogiri::HTML(Metanorma::Html::Generator.generate(document, theme: theme))
        end

        it "renders the ISO logo on the cover" do
          selector = 'span.cover-logo.cover-logo-color-light[aria-label="ISO logo"] > svg'
          expect(page.at_css(selector)&.[]("height")).to eq("48")
        end

        it "renders the ISO logo in the header" do
          selector = 'header span.brand-logo.brand-logo-color-light[aria-label="ISO logo"] > svg'
          expect(page.at_css(selector)&.[]("height")).to eq("26")
        end
      end
    end
  end
end
