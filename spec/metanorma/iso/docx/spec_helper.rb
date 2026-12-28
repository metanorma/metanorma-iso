# frozen_string_literal: true

require "bundler/setup"
require "lutaml/model"
require "nokogiri"
require "zip"
require "rspec"

require "metanorma/document"
require "metanorma/iso/document"
require "uniword"

require "metanorma/iso/docx"

RSpec.configure do |config|
  config.expect_with :rspec do |c|
    c.syntax = :expect
  end
  config.disable_monkey_patching!

  # Isolate the global lutaml-model XML adapter from spec-file side
  # effects. Plurimath's mml load writes Lutaml::Model::Config.xml_adapter_type
  # (the process-wide adapter), so examples parsed after the first math
  # conversion see a different engine than examples parsed before it:
  # under :ox whitespace-only text nodes vanish from element_order
  # ("bold" + "italic" rendered without the separating space), and under
  # the unset/leptris state lutaml-model's map_all_content drops
  # SourcecodeBody content entirely. Pin :nokogiri — the engine that
  # preserves both — and restore it before every example so every spec
  # parses under the same adapter regardless of file order.
  config.before do
    Lutaml::Model::Config.xml_adapter_type = SPEC_XML_ADAPTER
  end
end

# Parse under an adapter that populates lutaml's mixed-content metadata
# (element_order, map_all_content). lutaml-model 0.8.x's leptris adapter
# populates neither, which makes spec results depend on whether some
# earlier example happened to flip the engine; nokogiri is deterministic.
# Mirrors ModelUtils#parse_model_with_ordering in lib code.
def parse_model_with_ordering(model_class, xml)
  if defined?(Lutaml::Model::AdapterScope)
    Lutaml::Model::AdapterScope.with(xml: :nokogiri) do
      model_class.from_xml(xml)
    end
  else
    model_class.from_xml(xml)
  end
end

def parse_iso_document(xml)
  parse_model_with_ordering(Metanorma::IsoDocument::Root, xml)
end

def minimal_iso_xml(body = "")
  <<~XML
    <iso-standard xmlns="https://www.metanorma.org/ns/iso">
      #{body}
    </iso-standard>
  XML
end

# Cache adapters across examples to avoid reloading the DOCX template each time.
# The template is immutable so sharing the adapter is safe.
ADAPTER_CACHE = {}

# The lutaml-model XML adapter every docx example parses under; see the
# RSpec.configure block for why the pin is required.
SPEC_XML_ADAPTER = :nokogiri

def build_adapter(**opts)
  key = opts.hash
  cached = ADAPTER_CACHE[key]
  return cached if cached

  adapter = Metanorma::Iso::Docx::Adapter.new(**opts)
  ADAPTER_CACHE[key] = adapter
  adapter
end

def extract_docx(path)
  require "zip"
  Zip::File.open(path) do |zip|
    doc = Nokogiri::XML(zip.find_entry("word/document.xml").get_input_stream.read)
    ns = { "w" => "http://schemas.openxmlformats.org/wordprocessingml/2006/main" }
    yield doc, ns
  end
end

def convert_and_extract(adapter, xml)
  Dir.mktmpdir do |dir|
    path = File.join(dir, "output.docx")
    adapter.convert(xml, path)
    pkg = Uniword::Docx::Package.from_file(path)
    yield pkg
  end
end

# First paragraph style ID of a Uniword paragraph. uniword 1.2+ made
# ParagraphProperties#style a collection ("multiple tolerated"): parsed
# paragraphs yield an Array of StyleReference, while ParagraphBuilder assigns
# a single StyleReference. Tolerate both shapes (and nil).
def para_style_value(para)
  style = para.properties&.style
  style = style.first if style.is_a?(Array)
  style&.value
end

# Full string content of a Uniword run. uniword 1.2+ made Run#text a
# collection of Text objects, so substring checks must join first.
def run_text(run)
  Array(run.text).join
end

# A ToC entry paragraph's runs in document order. The entry text, tab and
# PAGEREF field sit inside a w:hyperlink; the TOC field begin/instr/
# separate (first entry) and end (last entry) are direct paragraph runs.
def entry_runs(para)
  inner = para.hyperlinks.flat_map(&:runs)
  return para.runs if inner.empty?

  runs = para.runs
  lead = runs.first&.field_char&.fldCharType == "begin" ? runs.first(3) : []
  trail = runs.drop(lead.size)
  lead + inner + trail
end
