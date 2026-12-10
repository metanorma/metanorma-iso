# frozen_string_literal: true

require "bundler/setup"
require "fileutils"
require "tmpdir"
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
        <sections><clause id="c"><title>Scope</title><p>Body text.</p></clause></sections>
        <colophon><clause id="col"><p>Colophon publisher line</p></clause></colophon>
      </metanorma>
    XML
  end
  let(:root) { Metanorma::Iso::Document::Root.from_xml(xml) }

  def render_with(renderer_class)
    renderer_class.new.generate_full_document(root)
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
      Class.new(described_class) { @theme_dir = dir }
    end

    it "uses the flavor cover template" do
      expect(render_with(flavor_renderer)).to include('class="flavor-cover"')
    end
  end
end
