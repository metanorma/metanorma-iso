# frozen_string_literal: true

# Builds <OUT_DIR>/<idx>.presentation.xml from the source adoc files of
# SOURCES.tsv, in memory (nothing is written next to the sources).
#
#   QA_GEMFILE=.scratch/qa-docx/Gemfile ruby scripts/docx-qa/build.rb \
#     scripts/docx-qa/sources.tsv PATH/TO/mn-samples-iso .scratch/qa-docx/pres
#
# SOURCES.tsv is idx<TAB>path relative to the mn-samples-iso checkout.
ENV["BUNDLE_GEMFILE"] = File.expand_path(ENV.fetch("QA_GEMFILE", ".scratch/qa-docx/Gemfile"))
require "bundler/setup"
require "fileutils"
$LOAD_PATH.unshift(ENV["LUTAML_LIB"]) if ENV["LUTAML_LIB"]
require "metanorma-iso"
require "metanorma/iso/presentation/presentation_xml_convert"

sources, root, out = ARGV
FileUtils.mkdir_p(out)
File.readlines(sources, chomp: true).reject(&:empty?).each do |line|
  idx, rel = line.split("\t", 2)
  file = File.join(root, rel)
  begin
    dir = File.dirname(file)
    xml = Dir.chdir(dir) do
      Asciidoctor.convert(File.read(file), backend: :iso, header_footer: true,
                                           safe: :unsafe, base_dir: dir,
                                           attributes: { "docfile" => file })
    end
    pres = Metanorma::Iso::Presentation::XMLConvert.new({}).convert(idx, xml, true)
    File.write(File.join(out, "#{idx}.presentation.xml"), pres)
    warn "built #{idx} #{pres.size}"
  rescue Exception => e # rubocop:disable Lint/RescueException -- the logger raises SystemExit
    warn "FAIL #{idx}: #{e.class}: #{e.message.lines.first&.strip}"
  end
end
