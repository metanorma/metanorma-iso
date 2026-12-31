require "pubid"

module Metanorma
  module Iso
    module Presentation
    class XMLConvert < Metanorma::Presentation::XMLConvert
      def xref_init(lang, script, _klass, labels, options)
        @xrefs = Xref.new(lang, script, xref_host(@lang, @script), labels,
                          options)
      end

      def eref_delim(delim, type)
        if delim == ";" then ";"
        else type == "list" ? " " : delim
        end
      end

      def can_conflate_eref_rendering?(refs)
        super or return false
        first = subclause?(nil, refs.first.at(ns("./locality/@type"))&.text,
                           refs.first.at(ns("./locality/referenceFrom"))&.text)
        refs.all? do |r|
          subclause?(nil, r.at(ns("./locality/@type"))&.text,
                     r.at(ns("./locality/referenceFrom"))&.text) == first
        end
      end

      def locality_delimiter(loc)
        loc&.next_element&.attribute("type")&.text == "list" and
          return { conn: " " }
        super
      end

      def eref_localities_conflated(refs, target, node)
        droploc = node["droploc"]
        node["droploc"] = true
        ret = resolve_eref_connectives(eref_locality_stacks(refs, target,
                                                            node))
        node["droploc"] = droploc
        eref_localities1({ target:, number: "pl",
                           type: prefix_clause(target,
                                               refs.first.at(ns("./locality"))),
                           from: l10n(ret[1..].join),
                           node:, lang: @lang })
      end

      def prefix_clause(target, loc)
        loc["type"] == "clause" or return loc["type"]

        if subclause?(target, loc["type"],
                      loc&.at(ns("./referenceFrom"))&.text)
          ""
        else "clause"
        end
      end

      def subclause?(target, type, from)
        (from&.include?(".") && type == "clause") ||
          type == "list" ||
          target&.delete("<>")&.match(/^IEV$|^IEC 60050-/)
      end

      # ISO has not bothered to communicate to us what most of these
      # span classes mean
      LOCALITY2SPAN = {
        annex: "citeapp",
        dunno: "citebase",
        dunno2: "citebib",
        dunno3: "citebox",
        dunno4: "citeen",
        dunno5: "citeeq",
        figure: "citefig",
        dunno6: "citefn",
        clause: "citesec",
        dunno7: "citesection",
        table: "citetbl",
        dunno8: "citetfn",
      }.freeze

      def locality_span_wrap(ret, type)
        type or return ret
        # Two-pointer trim: a quantified trim regex over library input is
        # quadratic on whitespace-heavy strings (CodeQL
        # rb/polynomial-redos).
        lead = 0
        lead += 1 while lead < ret.length && ret[lead].match?(/\s/)
        trail = ret.length
        trail -= 1 while trail > lead && ret[trail - 1].match?(/\s/)
        return ret if lead == trail

        ret = [ret[0...lead], ret[lead...trail], ret[trail..]]
        spanclass = LOCALITY2SPAN[type.to_sym] and
          ret[1] = "<span class='#{spanclass}'>#{ret[1]}</span>"
        ret.join
      end

      # Suspended, introduced for GB as ordinal, not desired for non-integer
      # localities, or for JIS
      def eref_localities1_zh(opt)
        ret = " 第<esc>#{opt[:from]}</esc>" if opt[:from]
        ret += "&#x2013;<esc>#{opt[:upto]}</esc>" if opt[:upto]
        opt[:node]["droploc"] != "true" &&
          !subclause?(opt[:target], opt[:type], opt[:from]) and
          ret += eref_locality_populate(opt[:type], opt[:node], "sg")
        ret += ")" if opt[:type] == "list"
        locality_span_wrap(ret, opt[:type])
      end

      def eref_localities1(opt)
        opt[:type] == "anchor" and return nil
        opt[:type] = opt[:type].downcase
        # %w(zh ko ja).include?(opt[:lang]) and
        # return l10n(eref_localities1_zh(opt))
        ret = ""
        opt[:node]["droploc"] != "true" &&
          !subclause?(opt[:target], opt[:type], opt[:from]) and
          ret = eref_locality_populate(opt[:type], opt[:node], opt[:number])
        ret += " <esc>#{opt[:from]}</esc>" if opt[:from]
        ret += "&#x2013;<esc>#{opt[:upto]}</esc>" if opt[:upto]
        ret += ")" if opt[:type] == "list"
        ret = l10n(ret)
        locality_span_wrap(ret, opt[:type])
      end

      # 7 a) : Clause 7 a), but Clause 7 List 1 a)
      def prefix_container(container, linkend, node, target)
        prefix_container?(container, node) or return linkend
        container_container = prefix_container_container(container)
        nested_xref, container_label =
          prefix_container_template(container, node, target)
        container_label = prefix_container(container_container,
                                           container_label, node, target)
        l10n(connectives_spans(nested_xref
          .sub("%1", "<span class='fmt-xref-container'><esc>#{container_label}</esc></span>")
          .sub("%2", "<esc>#{linkend}</esc>")))
      end

      def prefix_container_template(container, node, target)
        nested_xref = @i18n.nested_xref
        container_label = anchor_xref(node, container)
        if @xrefs.anchor(target, :type) == "listitem" &&
            !@xrefs.anchor(target, :refer_list)
          nested_xref = "%1 %2"
          # n = @xrefs.anchor(container, :label) and container_label = n
        end
        [nested_xref, container_label]
      end

      def expand_citeas(text)
        ret = super or return
        ret.include?("<span") and return ret
        std_docid_semantic(super)
      end

      def anchor_value(id)
        locality_span_wrap(super, @xrefs.anchor(id, :subtype) ||
                           @xrefs.anchor(id, :type))
      end

      def anchor_linkend1(node)
        locality_span_wrap(super, @xrefs.anchor(node["target"], :subtype) ||
                           @xrefs.anchor(node["target"], :type))
      end

      def annotate_docid?(_id)
        true
      end

      def std_docid_span_classes(id)
        id.gsub('class="publisher"', 'class="stdpublisher"')
          .gsub('class="docnumber"', 'class="stddocNumber"')
          .gsub('class="part"', 'class="stddocPartNumber"')
          .gsub('class="year"', 'class="stdyear"')
      end
    end
  end
end
end
