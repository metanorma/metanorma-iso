# frozen_string_literal: true

require "bundler/setup"
require "lutaml/model"

require "pathname"

REPO_ROOT = Pathname.new(File.expand_path("../..", __dir__))
FIXTURES_ROOT = REPO_ROOT.join("spec", "fixtures").freeze

# Loaded standalone (without the top-level spec/spec_helper.rb), so the
# shared Moxml parse helpers come in directly.
require_relative "../support/moxml_trees"
require "sts"
require "metanorma/document"
require "metanorma/iso/document"

require "metanorma/iso/sts"

module TransformerTestHelpers
  def make_context(source_document = nil)
    Metanorma::Iso::Sts::Transformer::Context.new(source_document)
  end

  def rice_xml_path
    File.expand_path("../examples/rice.presentation.xml", __dir__)
  end

  class MockModel
    def initialize(attrs = {})
      @attrs = attrs
    end

    def method_missing(name, *args)
      if name.to_s.end_with?("=") && args.length == 1
        @attrs[name.to_s.chomp("=").to_sym] = args[0]
      elsif @attrs.key?(name)
        @attrs[name]
      end
    end

    def respond_to_missing?(*)
      true
    end
  end

  def mock_bibdata(**overrides)
    MockModel.new({
      titles: [],
      docnumber: "99999",
      edition: nil,
      version: nil,
      date: [],
      contributor: [],
      copyright: [],
      language: ["en"],
      doc_identifier: [],
      ext: nil,
      status: nil,
    }.merge(overrides))
  end

  def mock_contributor(role_type: "publisher", abbr: "ISO")
    MockModel.new(
      role: MockModel.new(type: role_type),
      organization: MockModel.new(name: abbr, abbreviation: abbr),
    )
  end

  def mock_copyright(from: "2025", owner_name: "ISO")
    MockModel.new(
      from: from,
      owner: MockModel.new(
        organization: MockModel.new(name: owner_name, abbreviation: owner_name),
      ),
    )
  end

  def mock_ext(doctype: "international-standard", **overrides)
    MockModel.new({
      doctype: doctype,
      structuredidentifier: nil,
      editorial_group: nil,
      ics: nil,
    }.merge(overrides))
  end

  def mock_status(stage: "60")
    MockModel.new(stage: stage, stage_abbreviation: nil)
  end

  def mock_date(type: "released", on: "2025-01-01")
    MockModel.new(type: type, on: MockModel.new(content: on))
  end
end

RSpec.configure do |config|
  config.include TransformerTestHelpers
  config.expect_with :rspec do |c|
    c.syntax = :expect
  end
end
