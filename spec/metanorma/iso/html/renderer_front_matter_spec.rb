# frozen_string_literal: true

require "bundler/setup"
require "fileutils"
require "tmpdir"
require_relative "../../../support/moxml_trees"
require "metanorma/document"
require "metanorma-iso"
require "metanorma/iso/document"
require "metanorma/iso/html"

# render_document must go through the engine's front matter slots (so a
# flavor theme's cover_template is used) and must render the colophon.
RSpec.describe Metanorma::Iso::Html::Renderer do
  let(:xml) do
    <<~XML
      <metanorma xmlns="https://www.metanorma.org/ns/standoc" type="presentation">
        <bibdata>
          <title language="en" type="main">Invented sample title</title>
          <docidentifier>TST 1</docidentifier>
          <language>en</language>
        </bibdata>
        <boilerplate>
          <copyright-statement><clause><p>Sample copyright notice.</p></clause></copyright-statement>
        </boilerplate>
        <sections><clause id="c"><title>Scope</title><p>Body text.</p></clause></sections>
        <colophon><clause id="col"><p>Colophon publisher line</p></clause></colophon>
      </metanorma>
    XML
  end
  let(:root) { Metanorma::Iso::Document::Root.from_xml(xml) }

  def render_with(renderer_class)
    renderer_class.new.generate_full_document(root)
  end

  it "renders the boilerplate immediately after the default ISO cover" do
    html = render_with(described_class)
    # Moxml's CSS does not match a class-only selector after a
    # combinator; name the elements.
    expect(moxml_html(html)
      .at_css("div.title-section + hr.cover-separator + div.prefatory-section")&.text)
      .to include("Sample copyright notice.")
  end

  it "renders the boilerplate text only once" do
    expect(render_with(described_class).scan("Sample copyright notice.").size).to eq(1)
  end

  it "renders the colophon once, after the sections" do
    html = render_with(described_class)
    expect(html.scan("Colophon publisher line").size).to eq(1)
  end

  it "places the colophon after the body text" do
    html = render_with(described_class)
    expect(html.index("Body text.")).to be < html.index("Colophon publisher line")
  end

  context "with a flavor theme that declares a cover_template" do
    let(:flavor_root_class) do
      stub_const("FrontMatterFlavorRoot", Class.new(Lutaml::Model::Serializable))
      FrontMatterFlavorRoot.class_eval do
        include Metanorma::Standoc::Document::RootAttributes

        attribute :bibdata, ::Relaton::Iso::Bibdata
        attribute :preface, Metanorma::Iso::Document::Sections::IsoPreface
        attribute :sections, Metanorma::Iso::Document::Sections::IsoSections
        attribute :annex, Metanorma::Iso::Document::Sections::IsoAnnexSection,
                  collection: true

        xml do
          element "metanorma"
          namespace Metanorma::Standoc::Document::Namespace
          Metanorma::Standoc::Document::RootXmlMapping.apply(self)
        end
      end
      FrontMatterFlavorRoot
    end

    let(:theme_dir) do
      dir = File.join(Dir.mktmpdir, "flavor")
      FileUtils.cp_r(Metanorma::Iso::Html::THEME_DIR, dir)
      File.open(File.join(dir, "theme.yaml"), "a") do |f|
        f.puts "cover_template: cover.html.liquid"
      end
      File.write(File.join(dir, "templates", "cover.html.liquid"),
                 %(<div class="flavor-cover">{{ title }}</div>))
      dir
    end

    let(:flavor_renderer) do
      dir = theme_dir
      root_class = flavor_root_class
      Class.new(described_class) do
        @theme_dir = dir
        register_render root_class, :render_document
      end
    end

    it "uses the flavor cover template" do
      expect(render_with(flavor_renderer)).to include('class="flavor-cover"')
    end

    it "renders boilerplate from a flavor's own document root" do
      document = flavor_root_class.from_xml(xml)
      html = flavor_renderer.new.generate_full_document(document)
      expect(moxml_html(html).at_css("div.flavor-cover + div.prefatory-section")&.text)
        .to include("Sample copyright notice.")
    end
  end
end
