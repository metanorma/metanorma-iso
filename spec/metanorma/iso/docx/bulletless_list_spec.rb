# frozen_string_literal: true

require_relative "spec_helper"

RSpec.describe "bulletless lists in ISO DOCX" do
  let(:adapter) { build_adapter }

  def paragraphs_of(inner)
    xml = minimal_iso_xml(<<~INNER)
      <sections>
        <clause id="c1">
          <title>Scope</title>
          #{inner}
        </clause>
      </sections>
    INNER
    convert_and_extract(adapter, xml) do |pkg|
      return pkg.document.body.paragraphs
    end
  end

  def para_with(paras, needle)
    paras.find { |p| p.runs.map { |r| run_text(r) }.join.include?(needle) }
  end

  def numbering(para)
    para.properties&.numbering_properties
  end

  def full_text(para)
    para.runs.map { |r| r.tab ? "<TAB>" : run_text(r) }.join
  end

  def empty_fmt_name(id)
    %(<fmt-name><semx element="autonum" source="#{id}"></semx></fmt-name>)
  end

  def labelled_fmt_name(id, label)
    %Q{<fmt-name><semx element="autonum" source="#{id}">#{label}</semx><span class="fmt-label-delim">)</span></fmt-name>}
  end

  it "renders unordered bulletless lists as plain paragraphs without numbering" do
    paras = paragraphs_of(<<~INNER)
      <ul id="ul1" type="nobullet">
        <li id="l1">#{empty_fmt_name('l1')}<p>No bullet one.</p></li>
        <li id="l2">#{empty_fmt_name('l2')}<p>No bullet two.</p></li>
      </ul>
      <ul id="ul2" type="no-bullet">
        <li id="l3">#{empty_fmt_name('l3')}<p>Also no bullet.</p></li>
      </ul>
    INNER

    %w(No\ bullet\ one. No\ bullet\ two. Also\ no\ bullet.).each do |text|
      para = para_with(paras, text)
      expect(full_text(para)).to eq(text)
      expect(para_style_value(para)).to eq("BodyText")
      expect(numbering(para)).to be_nil
    end
  end

  it "renders ordered bulletless lists as plain paragraphs without numbering" do
    paras = paragraphs_of(<<~INNER)
      <ol id="ol1" type="none">
        <li id="l1">#{empty_fmt_name('l1')}<p>No number one.</p></li>
        <li id="l2">#{empty_fmt_name('l2')}<p>No number two.</p></li>
      </ol>
      <ol id="ol2" type="nobullet">
        <li id="l3">#{empty_fmt_name('l3')}<p>Also no number.</p></li>
      </ol>
    INNER

    %w(No\ number\ one. No\ number\ two. Also\ no\ number.).each do |text|
      para = para_with(paras, text)
      expect(full_text(para)).to eq(text)
      expect(para_style_value(para)).to eq("BodyText")
      expect(numbering(para)).to be_nil
    end
  end

  it "keeps numbering on an ordinary unordered list" do
    paras = paragraphs_of(<<~INNER)
      <ul id="ul1"><li id="l1"><p>Bulleted.</p></li></ul>
    INNER
    para = para_with(paras, "Bulleted.")

    expect(numbering(para)&.num_id&.value).to eq(adapter.resolver.numbering_id(:dash_list))
    expect(para_style_value(para)).to eq("ListContinue1")
  end

  it "keeps the literal label on an ordinary ordered list" do
    paras = paragraphs_of(<<~INNER)
      <ol id="ol1" type="arabic">
        <li id="l1">#{labelled_fmt_name('l1', '1')}<p>Numbered.</p></li>
      </ol>
    INNER
    para = para_with(paras, "Numbered.")

    expect(full_text(para)).to eq("1)<TAB>Numbered.")
    expect(para_style_value(para)).to eq("ListNumber1")
  end

  it "keeps the marker of an ordinary list nested in a bulletless item" do
    paras = paragraphs_of(<<~INNER)
      <ul id="ul1" type="nobullet">
        <li id="l1">#{empty_fmt_name('l1')}<p>No bullet.</p>
          <ul id="ul2"><li id="l2">#{empty_fmt_name('l2')}<p>Nested bullet.</p></li></ul>
        </li>
      </ul>
    INNER
    outer = para_with(paras, "No bullet.")
    nested = para_with(paras, "Nested bullet.")

    expect(numbering(outer)).to be_nil
    expect(para_style_value(outer)).to eq("BodyText")
    expect(numbering(nested)&.num_id&.value).to eq(adapter.resolver.numbering_id(:dash_list))
    expect(para_style_value(nested)).to eq("ListContinue2")
  end

  it "renders a bulletless list in a table cell without numbering" do
    xml = minimal_iso_xml(<<~INNER)
      <sections>
        <clause id="c1">
          <title>Scope</title>
          <table id="tb"><tbody><tr><td id="td1">
            <ul id="ul1" type="nobullet">
              <li id="l1">#{empty_fmt_name('l1')}<p>Cell no bullet.</p></li>
            </ul>
          </td></tr></tbody></table>
        </clause>
      </sections>
    INNER

    convert_and_extract(adapter, xml) do |pkg|
      cell = pkg.document.body.tables.first.rows.first.cells.first
      para = para_with(cell.paragraphs, "Cell no bullet.")

      expect(full_text(para)).to eq("Cell no bullet.")
      expect(numbering(para)).to be_nil
    end
  end
end
