# frozen_string_literal: true

require "spec_helper"

# Shadow parity (issue #1732): the text_pattern rules in iso-style-text.yml run
# beside the retained StyleXxxRule classes, which stay the runtime
# implementation. Same code, same paragraphs, same messages. The declarative
# finding is on the paragraph and the legacy one on its container, so the
# container is read from the paragraph's parent in the projection.
module TextPatternShadowFixtures
  # [code, class] => [[label, body, expected finding count]]
  FIXTURES = {
    ["ISO_62", "StyleAOrAnRule"] => [
      ["a before silent h", ["It is a hour long."], 1],
      ["an before y sound", ["An user and an unique case, an union."], 3],
      ["repeated match once", ["a hour, a hour"], 1],
      ["correct", ["an hour and a user"], 0],
    ],
    ["ISO_64", "StyleAbbrevPluralRule"] => [
      ["MSSs", ["Several MSSs."], 1],
      ["twice reports once", ["MSSs and MSSs"], 1],
      ["lower case is not matched", ["msss"], 0],
    ],
    ["ISO_65", "StyleAbbrevTablesOnlyRule"] => [
      ["min and max", ["The min. and max. values and the lab. test."], 3],
      ["written in full", ["The minimum value."], 0],
    ],
    ["ISO_76", "StyleComplianceRule"] => [
      ["variants", ["Compliance with non-compliant and Noncompliance."], 3],
      ["conformity", ["Conformity."], 0],
    ],
    ["ISO_89", "StyleFamilySuiteRule"] => [
      ["family and suite", ["A family of standards or a Suite of standards."], 2],
      ["none", ["A set of documents."], 0],
    ],
    ["ISO_91", "StyleFormulaeRule"] => [
      ["formulas", ["Two Formulas apply, formulas."], 1],
      ["formulae", ["Two formulae."], 0],
    ],
    ["ISO_94", "StyleImpreciseRefsRule"] => [
      ["following clause", ["See the following clause and the table below."], 2],
      ["precise", ["See Clause 5."], 0],
    ],
    ["ISO_97", "StyleInformativeNormativeRule"] => [
      ["normative annex", ["See normative Annex A and Informative Table 2."], 2],
      ["plain", ["See Annex A."], 0],
    ],
    ["ISO_98", "StyleInterlabRule"] => [
      ["round robin", ["A round robin and ring tests."], 2],
      ["none", ["An interlaboratory comparison."], 0],
    ],
    ["ISO_104", "StyleNoNosRule"] => [
      ["nos.", ["Nos. 1 and 2, Nos. 3."], 1],
      ["nos", ["Nos 1 and 2."], 0],
    ],
    ["ISO_106", "StyleOrdinalsRule"] => [
      ["firstly", ["Firstly this, secondly that."], 2],
      ["first", ["First this."], 0],
    ],
    ["ISO_109", "StylePerCentRule"] => [
      ["percent", ["Ten percent and Percent."], 2],
      ["per cent", ["Ten per cent."], 0],
    ],
    ["ISO_110", "StylePluralSTermRule"] => [
      ["(s)", ["The value(s) and item( s )."], 2],
      ["lone parenthesis", ["Text (s) only."], 0],
    ],
    ["ISO_113", "StyleSelfReferenceRule"] => [
      ["self reference", ["This International Standard and this standard and this part of ISO 1."], 3],
      ["this document", ["This document."], 0],
    ],
    ["ISO_116", "StyleUnitsRule"] => [
      ["no space", ["5% and 10%."], 2],
      ["space", ["5 %"], 0],
    ],
  }.freeze

  # Containers the retained rules reach: the findings must be identical.
  COVERED = {
    "clause" => ->(p) { %(<sections><clause id="x"><title>T</title>#{p}</clause></sections>) },
    "annex" => ->(p) { %(<annex id="x"><title>A</title>#{p}</annex>) },
    "appendix" => ->(p) { %(<annex id="a"><title>A</title><appendix id="x"><title>T</title>#{p}</appendix></annex>) },
    "list item" => ->(p) { %(<sections><clause id="c"><ul id="u"><li id="x">#{p}</li></ul></clause></sections>) },
    "admonition" => ->(p) { %(<sections><clause id="c"><admonition id="x" type="warning">#{p}</admonition></clause></sections>) },
    "example" => ->(p) { %(<sections><clause id="c"><example id="x">#{p}</example></clause></sections>) },
    "quote" => ->(p) { %(<sections><clause id="c"><quote id="x">#{p}</quote></clause></sections>) },
    "definitions" => ->(p) { %(<sections><definitions id="x"><title>S</title>#{p}</definitions></sections>) },
    "foreword" => ->(p) { %(<preface><foreword id="x">#{p}</foreword></preface>) },
    "introduction" => ->(p) { %(<preface><introduction id="x">#{p}</introduction></preface>) },
    "abstract" => ->(p) { %(<preface><abstract id="x">#{p}</abstract></preface>) },
    "no paragraphs" => ->(_) { "<sections/>" },
  }.freeze

  # Containers whose paragraphs the retained rules never reach (they walk
  # only model nodes that declare +paragraphs+). The declarative rule scans
  # every paragraph, so it also reports here: a coverage gain to be accepted
  # before the retained classes are retired. Pinned so a change is noticed.
  GAPS = {
    "note" => ->(p) { %(<sections><clause id="c"><note id="x">#{p}</note></clause></sections>) },
    "table cell" => ->(p) { %(<sections><clause id="c"><table id="t"><tbody><tr><td id="x">#{p}</td></tr></tbody></table></clause></sections>) },
    "definition list" => ->(p) { %(<sections><clause id="c"><dl id="d"><dt>A</dt><dd id="x">#{p}</dd></dl></clause></sections>) },
    "term note" => ->(p) { %(<sections><terms id="t"><term id="x"><preferred><expression><name>a</name></expression></preferred><termnote id="n">#{p}</termnote></term></terms></sections>) },
    "figure note" => ->(p) { %(<sections><clause id="c"><figure id="f"><note id="x">#{p}</note></figure></clause></sections>) },
    "references" => ->(p) { %(<bibliography><references id="x" normative="true"><title>N</title>#{p}</references></bibliography>) },
  }.freeze

  STEM_PARAGRAPH = '<p>Text <stem type="MathML"><math xmlns="http://www.w3.org/1998/Math/MathML"><mi>min.</mi></math><asciimath>min.</asciimath></stem> done.</p>'
end

# Keep this cross-rule parity spec in the validation component that CI runs.
RSpec.describe Metanorma::Iso::Validation::Rules::DeclarativeCatalog do # rubocop:disable RSpec/SpecFilePathFormat
  let(:validation) { Metanorma::Iso::Validation }
  let(:catalog) { described_class }

  def document(body)
    <<~XML
      <metanorma xmlns="https://www.metanorma.org/ns/standoc" type="semantic" flavor="iso">
        <bibdata><docidentifier>ISO 1</docidentifier></bibdata>
        #{body}
      </metanorma>
    XML
  end

  def context_for(xml)
    root = Metanorma::Iso::Document::Root.from_xml(xml)
    state = validation::ConverterState.new(document: "spec", amd: false, doctype: nil, vocab: false)
    validation::Context.new(root: root, log: nil, state: state, shared: nil, registry: nil)
  end

  def container_id(location)
    location.to_s.split("#", 2)[1]
  end

  def legacy(klass, context)
    rule = klass.new
    rule.applicable?(context) ? rule.check(context) : []
  end

  # Findings of the shadow rules, with each message decorated by the retained
  # class (build_issue adds the rule's citation), and the paragraph's parent id.
  def shadow(klass, context)
    rule = klass.new
    catalog.shadow_findings_for(klass.code_value, context).map do |finding|
      issue = rule.send(:build_issue, location: "X", params: finding.params)
      [issue.code, finding.node.parent["id"], issue.params]
    end
  end

  def legacy_signature(issues)
    issues.map { |i| [i.code, container_id(i.location), i.params] }
  end

  def normalized(list)
    list.sort_by(&:inspect)
  end

  it "has the accepted engine loaded" do
    expect(catalog.available?).to be(true)
  end

  it "loads every shadow rule with a retained class of the same code" do
    codes = TextPatternShadowFixtures::FIXTURES.keys.map(&:first)
    shadow_codes = catalog.shadow_rule_set.rules.map(&:code).uniq
    legacy_codes = TextPatternShadowFixtures::FIXTURES.keys.map { |_, name| validation::Rules.const_get(name).code_value }
    expect([shadow_codes, legacy_codes]).to match([match_array(codes), codes])
  end

  it "keeps shadow rules out of the registered catalog" do
    shadow_ids = catalog.shadow_rule_set.rules.map(&:id)
    active_ids = catalog.rule_set.rules.map(&:id)
    implementations = catalog.registrations.map { |e| e["implementation"] }
    expect([shadow_ids & active_ids, implementations.grep("shadow")]).to eq([[], []])
  end

  def paragraphs_xml(paragraphs)
    paragraphs.map { |text| "<p>#{text}</p>" }.join
  end

  TextPatternShadowFixtures::FIXTURES.each do |(_code, name), cases|
    describe name do
      let(:klass) { validation::Rules.const_get(name) }

      cases.each do |label, paragraphs, count|
        it "has the retained findings in a clause: #{label}" do
          context = context_for(document(TextPatternShadowFixtures::COVERED["clause"].call(paragraphs_xml(paragraphs))))
          retained = legacy(klass, context)
          expect([retained.size, normalized(shadow(klass, context))])
            .to eq([count, normalized(legacy_signature(retained))])
        end

        TextPatternShadowFixtures::COVERED.each do |container, wrap|
          next if container == "clause"

          it "matches the retained check in #{container}: #{label}" do
            context = context_for(document(wrap.call(paragraphs_xml(paragraphs))))
            expect(normalized(shadow(klass, context)))
              .to eq(normalized(legacy_signature(legacy(klass, context))))
          end
        end

        TextPatternShadowFixtures::GAPS.each do |container, wrap|
          it "also reports in #{container}, which the retained rule skips: #{label}" do
            context = context_for(document(wrap.call(paragraphs_xml(paragraphs))))
            expect([legacy(klass, context), shadow(klass, context).size]).to eq([[], count])
          end
        end
      end

      it "reads no formula source as prose" do
        context = context_for(document(TextPatternShadowFixtures::COVERED["clause"].call(TextPatternShadowFixtures::STEM_PARAGRAPH)))
        expect([legacy(klass, context), shadow(klass, context)]).to eq([[], []])
      end
    end
  end
end
