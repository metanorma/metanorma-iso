# frozen_string_literal: true

# Writes a DOCX per presentation XML of LIST with the ISO DOCX adapter, then
# checks each with docx_content_check.rb (metanorma/metanorma, script/).
#
#   QA_GEMFILE=.scratch/qa-docx/Gemfile CHECK_SCRIPT=/path/to/docx_content_check.rb \
#     ruby scripts/docx-qa/run.rb LIST OUT_DIR [BASE_LIB]
#
# LIST is idx<TAB>presentation-xml path (relative to the working directory).
# BASE_LIB, when given, is put first in the load path so that its
# metanorma/iso/docx/*.rb files shadow those of the working copy: that is how the
# "before" side runs the adapter files of an older commit (see README.md).
# LUTAML_LIB, when given, is put first too (see README.md).
# Output: OUT_DIR/<idx>.docx, <idx>.json (full report), summary.json.
ENV["BUNDLE_GEMFILE"] = File.expand_path(ENV.fetch("QA_GEMFILE", ".scratch/qa-docx/Gemfile"))
require "bundler/setup"
list, out, base_lib = ARGV
$LOAD_PATH.unshift(ENV["LUTAML_LIB"]) if ENV["LUTAML_LIB"]
$LOAD_PATH.unshift(File.expand_path(base_lib)) if base_lib
require "fileutils"
require "json"
require "metanorma-iso"
require "metanorma/iso/docx/adapter"
warn "using #{Metanorma::Iso::Docx::PrefaceRenderer.instance_method(:render).source_location.first}"
load ENV.fetch("CHECK_SCRIPT")

list = File.expand_path(list)
out = File.expand_path(out)
FileUtils.mkdir_p(out)
rows = {}
File.readlines(list, chomp: true).reject(&:empty?).each do |line|
  idx, xml = line.split("\t", 2)
  xml = File.expand_path(xml)
  docx = File.join(out, "#{idx}.docx")
  begin
    Dir.chdir(File.dirname(xml)) do
      Metanorma::Iso::Docx::Adapter.new(template: :dis).convert(File.read(xml), docx)
    end
    report = DocxContentCheck.check(xml, docx)
    File.write(File.join(out, "#{idx}.json"), JSON.pretty_generate(report))
    rows[idx] = report["types"].transform_values { |v| [v["missing"], v["expected"], v["missing_ids"]] }
    warn "ok #{idx} #{DocxContentCheck.summary(report)}"
  rescue StandardError, LoadError => e
    rows[idx] = "FAIL #{e.class}: #{e.message.lines.first&.strip}"
    warn "FAIL #{idx}: #{e.class}: #{e.message.lines.first&.strip}"
  end
end
File.write(File.join(out, "summary.json"), JSON.pretty_generate(rows))
