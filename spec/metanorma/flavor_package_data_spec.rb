# frozen_string_literal: true

require "spec_helper"
require "yaml"

# mxg #21/#34: the ISO flavor package data (data/iso) is what the Ruby
# shims read — theme and publisher assets, label-style profile, i18n
# tables and normative boilerplate. Legacy lib/ sources stay as fallbacks.
RSpec.describe "ISO flavor package data" do
  let(:package_dir) { File.expand_path("../../data/iso", __dir__) }
  let(:manifest) do
    YAML.safe_load(File.read(File.join(package_dir, "flavor.yaml"),
                             encoding: "UTF-8"), aliases: false)
  end

  it "declares publisher branding with the logo asset in the package" do
    branding = manifest.fetch("branding")

    expect(branding["name"])
      .to eq("International Organization for Standardization")
    expect(branding["abbreviation"]).to eq("ISO")
    expect(branding["logo"]).to eq("outputs/theme/assets/iso-logo.svg")
    expect(File.file?(File.join(package_dir, branding["logo"]))).to be(true)
  end

  it "loads the HTML theme and publisher marks from the package" do
    theme_dir = Metanorma::Iso::Html::THEME_DIR
    theme = Metanorma::Html::Theme.from_theme_dir(theme_dir)

    expect(theme_dir).to eq(File.join(package_dir, "outputs", "theme"))
    expect(theme.publisher_name).to eq("ISO")
    expect(theme.logo_file(publisher: "ISO", use: "cover",
                           style: "color-light")).to eq("iso-logo.svg")
    asset = theme.resolve_logo_asset("iso-logo.svg")
    expect(asset).to eq(File.join(theme_dir, "assets", "iso-logo.svg"))
    expect(File.file?(asset)).to be(true)
    expect(theme.resolve_template("index.html.liquid"))
      .to eq(File.join(theme_dir, "templates", "index.html.liquid"))
    expect(Metanorma::Iso::Html::Renderer.new.resolve_theme.theme_dir)
      .to eq(theme_dir)
  end

  it "resolves the label-style profile from the package ladl directory" do
    profile = Metanorma::Html::LabelProfile.resolve("iso")

    expect(Metanorma::Iso::Document::LABEL_STYLE)
      .to eq(File.join(package_dir, "ladl", "label_style.lml"))
    expect(profile)
      .to eq(File.join(package_dir, "ladl", "label_style.lml"))
    expect(File.file?(profile)).to be(true)
  end

  it "loads the i18n tables from the package" do
    expect(Metanorma::Iso::I18n::I18N_DIR)
      .to eq(File.join(package_dir, "i18n"))
    i18n = Metanorma::Iso::I18n.new("fr", "Latn")
    expect(i18n.get["all_rights_reserved"]).to eq("Tous droits réservés")
    en = Metanorma::Iso::I18n.new("en", "Latn")
    expect(en.get["all_rights_reserved"]).to eq("All rights reserved")
  end

  it "resolves the normative boilerplate from the package" do
    cleanup = Metanorma::Iso::Cleanup.new(Metanorma::Iso::Converter.new(:iso, {}))
    english = cleanup.boilerplate_file(nil)

    expect(english)
      .to eq(File.join(package_dir, "boilerplate", "boilerplate.adoc"))
    expect(File.file?(english)).to be(true)
    expect(File.file?(File.join(package_dir, "boilerplate",
                                "boilerplate-fr.adoc"))).to be(true)
    expect(File.read(File.join(package_dir, "boilerplate",
                               "boilerplate-fr.adoc")))
      .to include("REPRODUCTION INTERDITE")
  end
end
