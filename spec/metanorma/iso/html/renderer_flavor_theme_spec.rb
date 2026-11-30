# frozen_string_literal: true

require "bundler/setup"
require "metanorma/document"
require "metanorma-iso"
require "metanorma/iso/document"
require "metanorma/iso/html"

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
end
