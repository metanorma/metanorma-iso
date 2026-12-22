module Metanorma
  module Iso
    class Cleanup < Standoc::Cleanup
      def id_prefix(prefix, id, amd: false)
        # we're just inheriting the prefixes from parent doc
        amd and return id.text
        prefix.join("/") + (id.text.match?(%{^/}) ? "" : " ") + id.text
      end

      def get_id_prefix(xmldoc)
        xmldoc.xpath("//bibdata/contributor[role/@type = 'publisher']" \
                     "/organization").each_with_object([]) do |x, prefix|
          x1 = x.at("abbreviation")&.text || x.at("name")&.text
          prefix << x1
        end
      end

      # ISO as a prefix goes first
      def docidentifier_cleanup(xml)
        prefix = get_id_prefix(xml)
        amd = @amd ||
          %w(addendum supplement extract).include?(xml.at("//bibdata/ext/doctype")&.text)
        id = xml.at("//bibdata/ext/structuredidentifier/project-number") and
          id.content =
            id_prefix(prefix, id, amd:)
      end

      def format_ref(ref, type)
        ref = ref.sub(/ \(All Parts\)/i, "")
        super
      end

      PUBLISHER = "./contributor[role/@type = 'publisher']/organization".freeze
      ISO_NAME = "International Organization for Standardization".freeze
      IEC_NAME = "International Electrotechnical Commission".freeze

      # Default publisher sort order for ISO documents: ISO first, IEC second,
      # then other standards, then everything else. A metanorma-taste config or
      # a per-document :sort-biblio-<abbrev>: attribute overrides this via the
      # shared Standoc::Ref helpers (e.g. OIML ranks OIML ahead of ISO/IEC).
      DEFAULT_PUBLISHER_SORT = [
        { abbrev: "ISO", name: ISO_NAME, rank: 1 },
        { abbrev: "IEC", name: IEC_NAME, rank: 2 },
      ].freeze

      def pub_class(bib)
        publisher_sort_rank(bib, DEFAULT_PUBLISHER_SORT)
      end

      def second_pub_class(bib, _first_pub = nil)
        publisher_sort_second(bib, DEFAULT_PUBLISHER_SORT)
      end

      # ISO also ranks a reference with only an untyped docidentifier as a
      # standards reference (historical pub_class behaviour), widening the base
      # typed-only definition.
      def biblio_standards_ref?(bib)
        super || !!bib.at("./docidentifier[not(@type)]")
      end

      def sort_biblio(bib)
        bib.sort { |a, b| sort_biblio_key(a) <=> sort_biblio_key(b) }
      end

      # sort by: doc class (ISO, IEC, other standard (not DOI &c), other
      # then second publisher
      # then standard class (docid class other than DOI &c)
      # then docnumber if present, numeric sort
      #      else alphanumeric metanorma id (abbreviation)
      # then doc part number if present, numeric sort
      # then doc id (not DOI &c)
      # then title
      def sort_biblio_key(bib)
        pubclass = pub_class(bib)
        second_pubclass = second_pub_class(bib, pubclass)
        num = bib.at("./docnumber")&.text
        id = bib.at("./docidentifier[@primary = 'true']") ||
          bib.at("./docidentifier[not(#{@conv.skip_docid} or @type = 'metanorma')]")
        metaid = bib.at("./docidentifier[@type = 'metanorma']")&.text
        abbrid = metaid unless /^\[\d+\]$/.match?(metaid)
        /\d-(?<partid>\d+)/ =~ id&.text
        type = id["type"] if id
        title = bib.at("./title[@type = 'main']")&.text ||
          bib.at("./title")&.text || bib&.at("./formattedref")&.text
        "#{pubclass} :: #{second_pubclass} :: #{type} :: " \
          "#{num.nil? ? abbrid : sprintf('%09d', num.to_i)} :: " \
          "#{sprintf('%09d', partid.to_i)} :: #{id&.text} :: #{title}"
      end

      def bibitem_cleanup(xmldoc)
        super
        cutoff = biblio_cutoff_date(xmldoc)
        unpublished_note(xmldoc, cutoff)
        withdrawn_note(xmldoc, cutoff)
      end

      # The citing document's publication date: reference status annotations
      # (withdrawn/replaced, under-preparation) are rewound to this date, so a
      # reference is not shown with a status change that only happened *after*
      # the citing document was published. metanorma/metanorma-standoc#941.
      def biblio_cutoff_date(xmldoc)
        bd = xmldoc.at("//bibdata") or return nil
        dates = bd.xpath("./date[@type = 'published' or @type = 'issued' or " \
                         "@type = 'circulated']/on").map { |d| iso_date(d.text) }
        if (y = bd.at("./copyright/from")&.text)&.match?(/^\d{4}$/)
          dates << Date.new(y.to_i, 12, 31)
        end
        dates.compact.max
      end

      # Complete a partial ISO date to the end of its period, so a status change
      # anywhere within the citing document's publication year still counts as
      # having occurred by publication.
      def iso_date(str)
        case str.to_s.strip
        when /^(\d{4})$/ then Date.new($1.to_i, 12, 31)
        when /^(\d{4})-(\d{2})/ then Date.new($1.to_i, $2.to_i, -1)
        else Date.parse(str) rescue nil
        end
      end

      def bibitem_note_types(bib)
        bib.xpath("./note/@type").map do |n|
          n.text.split(",").map(&:strip)
        end.flatten
      end

      def unpublished_note(xmldoc, cutoff = nil)
        xmldoc.xpath("//bibitem[not(./ancestor::bibitem)]").each do |b|
          n = bibitem_note_types(b)
          n.include?("Unpublished-Status") or unpublished_note1(b, cutoff)
        end
      end

      def unpublished_note1(bibitem, cutoff = nil)
        unpublished_ref?(bibitem) and return
        docid = bibitem.at("./docidentifier[@primary = 'true']") ||
          bibitem.at("./docidentifier[@type = 'ISO' or @type = 'IEC']") ||
          bibitem.at("./docidentifier")
        base_pubid, orig = parse_draft_docid(docid, bibitem)
        insert_unpub_note(bibitem, @i18n.under_preparation
          .gsub("%") { dated_draft_id(orig, base_pubid, cutoff) })
        draft_biblio_docid(orig, base_pubid, docid)
      end

      def parse_draft_docid(docid, bibitem)
        # Semantic ISO-vs-IEC identity, NOT the sort rank: pub_class is now
        # configurable (a taste may rerank ISO below OIML), so draft docid
        # parsing must use the publisher identity predicate directly.
        base_pubid = if PublisherIdentity.iso_publisher?(bibitem)
                       Pubid::Iso::Identifier
                     else Pubid::Iec::Identifier
                     end
        [base_pubid, base_pubid.parse(draft_parse_text(docid.text))]
      end

      # pubid 2's IEC grammar resolves the slash stage form ("IEC/PWI ...")
      # to a WorkingDocument whose rendering ignores stage/date mutations
      # (they are not part of its to_s template). The space form resolves
      # to InternationalStandard, which renders them. Normalize for draft
      # rendering.
      def draft_parse_text(text)
        text.to_s.sub(%r{\A(IEC)/(PWI|PNW)\s+}, '\1 \2 ')
      end

      def draft_biblio_docid(orig, base_pubid, docid)
        id = orig.dup
        # DIR 2 26.4's stage-less em-dash form ("ISO 17664-1:—") applies to a
        # plain draft's year slot. A supplement draft ("ISO .../DAM 1") keeps
        # its stage: stripping it leaves a bare "/" and an orphan number
        # (metanorma-iso#1696).
        unless id.is_a?(Pubid::Iso::SupplementIdentifier) ||
            id.is_a?(Pubid::Iec::SupplementIdentifier)
          # pubid derives stage from typed_stage; stage has no writer.
          id.typed_stage = nil
        end
        id.date = Pubid::Components::Date.new(year: 123456789)
        docid.children = id.to_s.sub("123456789", "—")
      end

      def dated_draft_id(orig, base_pubid, cutoff = nil)
        id = orig.dup
        id.date = Pubid::Components::Date.new(
          year: cutoff&.year || Date.today.year,
        )
        id.to_s
      end

      def unpublished_ref?(bibitem)
        PublisherIdentity.iso_iec_publisher?(bibitem) or return true
        ((s = bibitem.at("./status/stage")) && s.text.match?(/\d/) &&
         (s.text.to_i < 60)) or return true
        false
      end

      def withdrawn_note(xmldoc, cutoff = nil)
        xmldoc.xpath("//bibitem").each do |b|
          n = bibitem_note_types(b)
          n.include?("Unpublished-Status") and next
          withdrawn_ref?(b, cutoff) or next
          if id = replacement_standard(b)
            insert_unpub_note(b, @i18n.cancelled_and_replaced.gsub("%") { id })
          else insert_unpub_note(b, @i18n.withdrawn)
          end
        end
      end

      def withdrawn_ref?(bibitem, cutoff = nil)
        PublisherIdentity.iso_iec_publisher?(bibitem) or return false
        (s = bibitem.at("./status/stage")) && (s.text.to_i == 95) &&
          (t = bibitem.at("./status/substage")) && (t.text.to_i == 99) or
          return false
        # As-of-date: a withdrawal that only happened after the citing document
        # was published did not apply then. metanorma/metanorma-standoc#941.
        wd = withdrawal_date(bibitem)
        !(cutoff && wd && wd > cutoff)
      end

      # Date the reference was superseded/withdrawn: the earliest published date
      # of an obsoletedBy/updates successor.
      def withdrawal_date(bibitem)
        bibitem.xpath("./relation[@type = 'obsoletedBy' or @type = 'updates']" \
                      "/bibitem/date[@type = 'published' or @type = 'circulated']" \
                      "/on").map { |d| iso_date(d.text) }.compact.min
      end

      def replacement_standard(biblio)
        r = biblio.at("./relation[@type = 'updates']/bibitem") or return nil
        id = r.at("./formattedref | ./docidentifier[@primary = 'true'] | " \
                  "./docidentifier | ./formattedref") or return nil
        id.text
      end

      def insert_unpub_note(biblio, msg)
        biblio["suppress_status_note"] == "true" and return
        biblio.at("./language | ./script | ./abstract | ./status")
          .previous = %(<note type="Unpublished-Status"><p>#{msg}</p></note>)
      end
    end
  end
end
