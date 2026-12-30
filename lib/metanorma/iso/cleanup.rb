require_relative "cleanup_biblio"

module Metanorma
  module Iso
    class Cleanup < Standoc::Cleanup
      def copied_instance_variables
        super + %i[amd vocab]
      end

      def cleanup(xmldoc)
        super
        example_collapsible_cleanup(xmldoc)
        xmldoc
      end

      # ISO deliverables are print-oriented: the %collapsible example
      # option exists for interactive HTML in the source flavor, and its
      # <details> structure leaks confusingly into ISO DOCX/PDF
      # (metanorma-iso#1920, metanorma-pdfa#117).
      def example_collapsible_cleanup(xmldoc)
        xmldoc.xpath("//example[@collapsible = 'true']").each do |x|
          x.delete("collapsible")
        end
      end

      PRE_NORMREF_FOOTNOTES = "//preface//fn | " \
                              "//clause[@type = 'scope']//fn".freeze

      NORMREF_FOOTNOTES =
        "//references[@normative = 'true']//fn | " \
        "//clause[.//references[@normative = 'true']]//fn".freeze

      POST_NORMREF_FOOTNOTES =
        "//sections//clause[not(@type = 'scope')]//fn | " \
        "//annex//fn | //references[@normative = 'false']//fn | " \
        "//clause[.//references[@normative = 'false']]//fn".freeze

      NORM_REF =
        "//bibliography/references[@normative = 'true'][not(@hidden)] | " \
        "//bibliography/clause[.//references[@normative = 'true']] | " \
        "//sections//references[@normative = 'true'][not(@hidden)]"
          .freeze

      def other_footnote_renumber(xmldoc)
        seen = {}
        i = 0
        [PRE_NORMREF_FOOTNOTES, NORMREF_FOOTNOTES,
         POST_NORMREF_FOOTNOTES].each do |xpath|
          xmldoc.xpath(xpath).each do |fn|
            i, seen = other_footnote_renumber1(fn, i, seen)
          end
        end
      end

      def ol_cleanup(doc)
        doc.xpath("//ol[@type]").each do |x|
          x.delete("type")
        end
        doc.xpath("//ol[@explicit-type]").each do |x|
          x["type"] = x["explicit-type"]
          x.delete("explicit-type")
          @log.add("ISO_1", x)
        end
      end

      TERM_CLAUSE =
        "//sections/terms | " \
        "//sections//terms[not(preceding-sibling::clause)] | " \
        "//sections//clause[@type = 'terms'][not(descendant::definitions)] | " \
        "//sections/clause[not(@type = 'terms')][not(descendant::definitions)]//terms".freeze

      def sections_cleanup(xml)
        super
        @amd or return
        xml.xpath("//*[@inline-header]").each { |h| h.delete("inline-header") }
      end

      # The ISO boilerplate files carried by the flavor package
      # (data/iso/boilerplate, mxg #21/#34), with the legacy lib copy as
      # the migration fallback.
      PACKAGE_BOILERPLATE_DIR =
        File.expand_path("../../../data/iso/boilerplate", __dir__).freeze

      def boilerplate_file(_xmldoc)
        file = case @lang
               when "fr" then "boilerplate-fr.adoc"
               when "ru" then "boilerplate-ru.adoc"
               else "boilerplate.adoc"
               end
        packaged = File.join(PACKAGE_BOILERPLATE_DIR, file)
        File.file?(packaged) ? packaged : File.join(@libdir, file)
      end

      def footnote_cleanup(xmldoc)
        unpub_footnotes(xmldoc)
        super
      end

      def unpub_footnotes(xmldoc)
        xmldoc.xpath("//bibitem/note").each do |n|
          t = n["type"]&.split(",")&.map(&:strip) || []
          t.include?("Unpublished-Status") or next
          n.parent["suppress_status_note"] == "true" and next
          e = xmldoc.at("//eref[@bibitemid = '#{n.parent['anchor']}']") or next
          fn = n.children.to_xml
          n.elements&.first&.name == "p" or fn = "<p>#{fn}</p>"
          e.next = "<fn>#{fn}</fn>"
          add_id(e.next)
        end
      end

      def termdef_boilerplate_insert(xmldoc, isodoc, once = false)
        once = true
        super
      end

      def term_defs_boilerplate_cont(src, term, isodoc)
        @vocab and src.empty? and return
        super
      end

      def section_names_terms_cleanup(xml)
        @vocab and return
        super
      end

      def terms_terms_cleanup(xmldoc)
        @vocab and return
        super
      end

      def extract_publishers(xmldoc)
        xmldoc.xpath("//bibdata/contributor[role/@type = 'publisher']/" \
                     "organization").each_with_object([]) do |p, m|
          x = p.at("./abbreviation") || p.at("./name") or next
          m << x.children.to_xml
        end
      end

      def termdef_boilerplate_insert_locationx(xmldoc)
        f = xmldoc.at(self.class::TERM_CLAUSE)
        root = xmldoc.at("//sections/terms | //sections/clause[.//terms]")
        !f || !root and return f || root
        f.at("./preceding-sibling::clause") and return root
        f
      end

      def published?(status, _xmldoc)
        status.to_i.positive? && status.to_i >= 60
      end

      def bibdata_cleanup(xmldoc)
        super
        editorial_group_types(xmldoc)
      end

      DEFAULT_EDGROUP_TYPE = { "technical-committee": "TC",
                               subcommittee: "SC", workgroup: "WG" }.freeze

      def editorial_group_types(xmldoc)
        %w(technical-committee subcommittee workgroup).each do |v|
          v1 = v.sub("-", " ").capitalize
          xmldoc.xpath("//bibdata//subdivision[@type = '#{v1}']").each do |g|
            g["subtype"] ||= DEFAULT_EDGROUP_TYPE[v.to_sym]
          end
        end
      end
    end
  end
end
