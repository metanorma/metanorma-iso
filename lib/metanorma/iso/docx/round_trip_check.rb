# frozen_string_literal: true

require "nokogiri"
require "tmpdir"
require "uniword"
require "zip"

module Metanorma
  module Iso
    module Docx
      # Checks the release gate for any DOCX, including IEC output.
      class RoundTripCheck
        W = { "w" => "http://schemas.openxmlformats.org/wordprocessingml/2006/main" }.freeze
        CONTENT_TYPES = "http://schemas.openxmlformats.org/package/2006/content-types"
        RELATIONSHIPS = "http://schemas.openxmlformats.org/package/2006/relationships"
        STORIES = %r{\Aword/(?:header[^/]*|footer[^/]*|footnotes|endnotes)\.xml\z}
        # Select the Word semantics covered by the gate. This leaves volatile
        # properties, revision IDs and unrelated XML serialization out of it.
        DOCUMENT_CHECKS = {
          "paragraph text" => "//w:p",
          "table structure" => "//w:tbl | //w:tr | //w:tc",
          "paragraph styles" => "//w:p",
          "run styles" => "//w:p",
          "bookmarks" => "//w:bookmarkStart/@w:name",
          "fields" => "//w:instrText | //w:fldSimple/@w:instr",
          "hyperlinks" => "//w:hyperlink",
          "note references" => "//w:footnoteReference | //w:endnoteReference",
          "sections" => "//w:sectPr",
        }.freeze
        SECTION_PROPERTIES = %w[
          pgSz pgMar headerReference footerReference titlePg pgNumType
        ].freeze
        STYLE_PROPERTIES = %w[basedOn next link pPr/numPr/numId pPr/numPr/ilvl].freeze

        def self.check(path)
          Dir.mktmpdir("docx-round-trip-") do |dir|
            saved = File.join(dir, "round-trip.docx")
            Uniword::Builder::DocumentBuilder.from_file(path).save(saved)
            new.compare(path, saved)
          end
        end

        # Returns descriptions of differences that fail the gate.
        def compare(original, saved)
          diff = Uniword::Diff::PackageDiffer.new(original, saved, canon: true).diff
          changes = diff.added_parts.map { |part| "#{part}: part added" } +
            diff.removed_parts.map { |part| "#{part}: part removed" }
          Zip::File.open(original) do |before|
            Zip::File.open(saved) do |after|
              diff.modified_parts.each do |part|
                # Canon is supplementary: the explicit projections also cover
                # .rels and preserve literal Word text and sequence.
                changes.concat(compare_part(part.name, before, after))
              end
            end
          end
          changes
        end

        private

        def compare_part(name, before, after)
          return [] unless checked_part?(name)

          old_values = properties(name, parse(before.read(name)))
          new_values = properties(name, parse(after.read(name)))
          old_values.flat_map do |property, old|
            new = new_values.fetch(property)
            (0...[old.size, new.size].max).filter_map do |index|
              next if old[index] == new[index]

              "#{name} (#{property}, item #{index + 1}): #{old[index].inspect} -> #{new[index].inspect}"
            end
          end
        end

        def checked_part?(name)
          name.end_with?(".rels") || STORIES.match?(name) ||
            %w[[Content_Types].xml word/document.xml word/styles.xml word/numbering.xml word/settings.xml].include?(name)
        end

        def parse(xml)
          Nokogiri::XML(xml) { |config| config.strict.nonet }
        end

        def properties(name, doc)
          case name
          when "[Content_Types].xml"
            { "content types" => package_entries(doc, CONTENT_TYPES, %w[Extension PartName ContentType]) }
          when /\.rels\z/
            { "relationships" => package_entries(doc, RELATIONSHIPS, %w[Id Type Target TargetMode]) }
          when "word/document.xml" then document_properties(doc, DOCUMENT_CHECKS)
          when STORIES
            document_properties(doc, DOCUMENT_CHECKS.slice("paragraph text", "paragraph styles", "run styles"))
          when "word/styles.xml" then style_properties(doc)
          when "word/numbering.xml" then numbering_properties(doc)
          when "word/settings.xml" then settings_properties(doc)
          end
        end

        def package_entries(doc, namespace, attributes)
          doc.xpath("/p:*/p:*", "p" => namespace).map do |entry|
            [entry.name, *attributes.map { |attribute| entry[attribute] }]
          end.sort_by(&:inspect)
        end

        def document_properties(doc, checks)
          checks.to_h do |property, xpath|
            values = doc.xpath(xpath, W).map { |node| document_value(property, node) }
            [property, values]
          end
        end

        def document_value(property, node)
          case property
          when "paragraph text" then paragraph_text(node)
          when "table structure" then [node.name, node.ancestors.map(&:name)]
          when "paragraph styles" then signatures(node, "w:pPr/w:pStyle")
          when "run styles"
            paragraph_nodes(node, ".//w:r").map { |run| signatures(run, "w:rPr/w:rStyle") }
          when "hyperlinks" then [node.text, attributes(node)]
          when "sections" then sections(node)
          else signature(node)
          end
        end

        def paragraph_text(paragraph)
          xpath = ".//w:t | .//w:br | .//w:tab | .//w:cr | .//w:sym | .//w:noBreakHyphen"
          paragraph_nodes(paragraph, xpath).chunk { |node| node.name == "t" }
            .flat_map do |text, nodes|
              text ? [nodes.map(&:text).join] : nodes.map { |node| signature(node) }
            end
        end

        def paragraph_nodes(paragraph, xpath)
          paragraph.xpath(xpath, W).select do |node|
            node.at_xpath("ancestor::w:p[1]", W) == paragraph
          end
        end

        def sections(node)
          xpath = SECTION_PROPERTIES.map { |key| "w:#{key}" }.join(" | ")
          # A section's header/footer selector is its type, independent of XML order.
          signatures(node, xpath).sort_by(&:inspect)
        end

        def style_properties(doc)
          values = doc.xpath("/w:styles/w:style", W).map do |style|
            children = STYLE_PROPERTIES.map { |path| path.split("/").map { |name| "w:#{name}" }.join("/") }
            [style["w:styleId"], style["w:type"], signatures(style, children.join(" | ")).sort_by(&:inspect)]
          end
          { "styles" => values.sort_by(&:inspect) }
        end

        def numbering_properties(doc)
          mappings = doc.xpath("/w:numbering/w:num", W).map do |num|
            [num["w:numId"], num.at_xpath("w:abstractNumId/@w:val", W)&.value]
          end
          owner_names = %w[abstractNum num]
          levels = doc.xpath("/w:numbering/*//w:lvl", W).map do |level|
            owner = level.ancestors.find { |node| owner_names.include?(node.name) }
            [owner.name, owner["w:#{owner.name}Id"], level["w:ilvl"],
             signatures(level, "w:numFmt | w:lvlText").sort_by(&:inspect)]
          end
          { "numbering mappings" => mappings.sort_by(&:inspect),
            "numbering levels" => levels.sort_by(&:inspect) }
        end

        def settings_properties(doc)
          { "document variables" => signatures(doc, "/w:settings/w:docVars/w:docVar").sort_by(&:inspect),
            "header and field settings" => signatures(doc, "/w:settings/w:evenAndOddHeaders | /w:settings/w:updateFields").sort_by(&:inspect) }
        end

        def signatures(node, xpath)
          node.xpath(xpath, W).map { |child| signature(child) }
        end

        def signature(node)
          return node.value if node.is_a?(Nokogiri::XML::Attr)

          [node.name, attributes(node), node.text]
        end

        def attributes(node)
          node.attribute_nodes.reject { |attribute| attribute.namespace&.href == W["w"] && attribute.name.start_with?("rsid") }
            .map { |attribute| [attribute.namespace&.href.to_s, attribute.name, attribute.value] }.sort
        end
      end
    end
  end
end
