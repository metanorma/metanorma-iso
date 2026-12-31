module Metanorma
  module Iso
    module Presentation
    class XMLConvert < Metanorma::Presentation::XMLConvert
      def origin(docxml)
        short_style_origin(docxml)
        super
        bracketed_refs_processing(docxml)
      end

      def short_style_origin(docxml)
        docxml.xpath(ns("//fmt-origin")).each do |o|
          xref_empty?(o) or next
          fmt_origin_cite_full?(o) and o["style"] ||= "short"
        end
      end

      def fmt_origin_cite_full?(elem)
        sem_xml_descendant?(elem) and return false
        id = elem["bibitemid"] or return false
        b = @bibitem_lookup[id] or return false
        b["type"] != "standard" ||
          !b.at(ns("./docidentifier[not(@type = 'metanorma' or @type = 'metanorma-ordinal' or @type='author-date')]"))
      end

      # style [1] references as [Reference 1], eref or origin
      def bracketed_refs_processing(docxml)
        @elem_id_lookup = docxml.xpath("//*[@id]")
          .each_with_object({}) { |e, h| h[e["id"]] ||= e }
        (docxml.xpath(ns("//semx[@element = 'eref']")) -
        docxml.xpath(ns("//semx[@element = 'erefstack']//semx[@element = 'eref']")))
          .each { |n| bracket_eref_style(n) }
        docxml.xpath(ns("//semx[@element = 'erefstack']")).each do |n|
          bracket_erefstack_style(n)
        end
        docxml.xpath(ns("//semx[@element = 'origin']")).each do |n|
          bracket_origin_style(n)
        end
      end

      def bracket_eref_style(elem)
        semx = bracket_eref_original(elem) or return
        if semx["style"] == "superscript"
          elem.children.each { |c| c.wrap("<sup></sup>") }
          remove_preceding_space(elem)
        else
          r = @i18n.reference
          elem.add_first_child l10n("#{r} ")
        end
      end

      # Reference sources resolve through a one-pass id index: a
      # per-reference //*[@id = '...'] document scan is quadratic on
      # large vocabulary documents.
      def source_semx(elem)
        @elem_id_lookup[elem["source"]]
      end

      # is the eref corresponding to this semx a simple [n] reference?
      def bracket_eref_original(elem)
        semx = source_semx(elem) or return
        dup = elem.at(ns(".//fmt-eref | .//fmt-xref | .//fmt-origin"))
        non_locality_elems(semx).empty? or return
        /^\[\d+\]$/.match?(semx["citeas"]) or return
        %w(full short).include?(dup["style"]) and return
        semx
      end

      def bracket_erefstack_style(elem)
        semx, erefstack_orig = bracket_erefstack_style_prep(elem)
        semx.empty? and return
        if erefstack_orig && erefstack_orig["style"]
          elem.children.each do |e|
            e.name == "span" and e.remove
            e.text.strip.empty? and e.remove
          end
          elem.children.each { |c| c.wrap("<sup></sup>") }
          remove_preceding_space(elem)
        else
          r = @i18n.inflect(@i18n.reference, number: "pl")
          elem.add_first_child l10n("#{r} ")
        end
      end

      def bracket_erefstack_style_prep(elem)
        semx = elem.xpath(ns(".//semx[@element = 'eref']"))
          .filter_map { |e| bracket_eref_original(e) }
        erefstack_orig = source_semx(elem)
        [semx, erefstack_orig]
      end

      def bracket_origin_style(elem)
        bracket_eref_style(elem)
        insert_biblio_callout(elem)
      end

      def insert_biblio_callout(elem)
        semx = source_semx(elem) or return
        if ref = @bibitem_lookup[semx["bibitemid"]]
          Metanorma::Iso::PublisherIdentity
            .iso_iec_publisher?(ref, ns: method(:ns)) and return
          # is this reference cited with a [n],
          # even if it has its own SDO identifier?
          citeas = ref.at(ns("./docidentifier[@type = 'metanorma-ordinal']")) ||
            ref.at(ns("./docidentifier[@type = 'metanorma']")) ||
            ref.at(ns("./docidentifier[@scope = 'biblio-tag']"))
          citeas = citeas.text
        else
          citeas = semx["citeas"]
        end
        /^\[\d+\]$/.match?(citeas) or return
        elem << <<~XML
          <fmt-xref target='#{semx['bibitemid']}'><sup>#{citeas}</sup></fmt-xref>
        XML
      end

      def remove_preceding_space(elem)
        # Find the preceding text node that has actual content
        prec = elem.at("./preceding-sibling::text()" \
                       "[normalize-space(.) != ''][1]") or return
        prec.content.end_with?(" ") and prec.content = prec.content.rstrip
      end
    end
  end
end
end
