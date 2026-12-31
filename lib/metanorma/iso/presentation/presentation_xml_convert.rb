require_relative "init"
require "metanorma/presentation"
require_relative "presentation_xref"
require_relative "presentation_bibdata"
require_relative "presentation_section"
require_relative "presentation_terms"
require_relative "presentation_origin"
require_relative "../citation_style"

module Metanorma
  module Iso
    module Presentation
    class XMLConvert < Metanorma::Presentation::XMLConvert

      def presentation_xml_converter
        self.class.new(language: @lang, script: @script)
      end
      def convert_i18n_init(docxml)
        super
        update_i18n(docxml)
      end

      def convert1(docxml, filename, dir)
        # ISO-only (not inheriting flavours, and -- unlike instance_of? --
        # not tastes that reuse this class): gate on the document publisher.
        # metanorma/metanorma-oiml#13.
        @iso_class = Metanorma::Iso::PublisherIdentity
          .iso_publisher?(docxml.at(ns("//bibdata")), ns: method(:ns))
        if amd?(docxml)
          @oldsuppressheadingnumbers = @suppressheadingnumbers
          @suppressheadingnumbers = true
        end
        super
      end

      def block(docxml)
        amend docxml
        figure docxml
        sourcecode docxml
        formula docxml
        admonition docxml
        source docxml
        ul docxml
        ol docxml
        list_to_table docxml
        quote docxml
        permission docxml
        requirement docxml
        recommendation docxml
        requirement_render docxml
        @xrefs.anchors_previous =
          @xrefs.anchors.transform_values(&:dup) # store old xrefs of reqts
        @xrefs.parse docxml
        # TODO move this dependency around: requirements at root should be processed before everything else
        table docxml # have table include requirements newly converted to tables
        # table feeds dl
        dl docxml
        example docxml
        note docxml
      end

      def subfigure_delim
        "<span class='fmt-label-delim'>)</span>"
      end

      def figure_delim(elem)
        elem.at("./ancestor::xmlns:figure") ? "&#xa0; " : "&#xa0;&#x2014; "
      end

      def figure_name(elem)
        elem.at("./ancestor::xmlns:figure") and return ""
        super
      end

      def figure_label?(_elem)
        true
      end

      def example_span_label(_node, div, name)
        name.nil? and return
        div.span class: "example_label" do |_p|
          name.children.each { |n| parse(n, div) }
        end
      end

      def admonition1(elem)
        super
        admonition_outside_clauses(elem)
      end

      def admonition_outside_clauses(elem)
        elem.parent.name == "sections" or return
        wrap_in_bold(elem)
      end

      def wrap_in_bold(cell)
        cell.text? && cell.text.strip.empty? and return
        cell.text? and cell.swap("<strong>#{cell.to_xml}</strong>")
        %w(strong fn).include?(cell.name) and return
        cell.children.each { |p| wrap_in_bold(p) }
      end

      def bibrender_formattedref(formattedref, xml)
        %w(techreport standard).include? xml["type"] and return
        super
      end

      def ol_depth(node)
        depth = node.ancestors(@iso_class ? "ol" : "ul, ol").size + 1
        @counter.ol_type(node, depth)
      end

      def note1(elem)
        elem["type"] == "units" and return
        elem["type"] == "requirement" and return requirement_note1(elem)
        super
      end

      def requirement_note1(elem)
        elem["unnumbered"] = "true"
      end

      def formula_where(dlist)
        dlist.nil? and return
        (dlist.xpath(ns(".//dt")).size == 1 &&
          dlist.at(ns(".//dd"))&.elements&.size == 1 &&
          dlist.at(ns(".//dd/p"))) or return super
        formula_where_one(dlist)
      end

      def formula_where_one(dlist)
        dt = to_xml(dlist.at(ns(".//dt")).children)
        dd = to_xml(dlist.at(ns(".//dd/p")).children)
        dlist.previous = "<p>#{@i18n.where_one} #{dt} #{dd}</p>"
        dlist.remove
      end

      def table1(elem)
        table1_key(elem)
        if elem["class"] == "modspec"
          table1_modspec_name(elem)
          super
          elem.at(ns("./name"))&.remove
          table1_fmt_xref_modspec(elem)
        else super
        end
      end

      def table1_modspec_name(elem)
        if n = elem.at(ns(".//fmt-name"))
          n.remove.name = "name"
          elem.add_first_child(n)
        end
        elem.at(ns("./thead"))&.remove
      end

      def table1_fmt_xref_modspec(elem)
        p = elem.parent.parent.at(ns("./fmt-xref-label")) or return
        t = elem.at(ns("./fmt-xref-label")) or return
        n = t.at(ns("./span[@class='fmt-element-name'][2]")) or return
        while i = n.next
          i.remove
        end
        n.remove
        p.children.first.previous = to_xml(t.remove.children)
      end

      def table1_key(elem)
        elem.xpath(ns(".//key[not(./name)]")).each do |dl|
          dl.add_first_child "<name>#{@i18n.key}</name>"
        end
      end

      def labelled_ancestor(elem, exceptions = [])
        elem["class"] == "modspec" and return false
        super
      end

      def number_formatter_symbols
        { group: "&#xA0;", fraction_group: "&#xA0;",
          fraction_group_digits: 3, decimal: "," }
      end

      def implicit_reference(bib)
        bib.at(ns("./docidentifier"))&.text == "IEV" and return true
        super
      end

      def render_identifier(ident)
        ret = super
        ret[:sdo] = std_docid_semantic(ret[:sdo])
        ret
      end

      # ISO mandates sequential bibliography numbering. A `.metanorma`
      # docidentifier (e.g. `[ГОСТ 3295-73]`) must not suppress the
      # autonumber the way it does for other flavours.
      # https://github.com/metanorma/metanorma-iso/issues/1530
      def bibliography_bibitem_number_skip(bibitem)
        implicit_reference(bibitem) ||
          bibitem.at(ns(".//docidentifier[@type = 'metanorma-ordinal']")) ||
          bibitem["suppress_identifier"] == "true" ||
          bibitem["hidden"] == "true" || bibitem.parent["hidden"] == "true"
      end

      def admonition_delim(elem)
        if elem.at("./*[not(self::xmlns:name)]")&.name == "p"
          " &#x2014; "
        else
          ""
        end
      end

      def ul_label_list(_elem)
        if @docscheme == "1951"
          %w(&#x2013;)
        else
          %w(&#x2014;)
        end
      end

      def ol_label_template(_elem)
        ret = super
        @docscheme == "1951" and
          ret[:alphabet] = <<~SPAN.strip
            <span class="fmt-label-delim">(</span>%<span class="fmt-label-delim">)</span>
          SPAN
        ret
      end

      def fn_ref_label(fnote)
        if fnote.ancestors("table, figure").empty? ||
            !fnote.ancestors("name, fmt-name").empty?
          "<sup>#{fn_label(fnote)}" \
            "<span class='fmt-label-delim'>)</span></sup>"
        else
          super
        end
      end

      def citeas_cleanup1(citeas)
        ret = super
        if /^\[\d+\]$/.match?(ret)
          ret = @i18n.l10n("#{@i18n.reference} #{ret}")
        end
        ret
      end

      def date_note_process(bib)
        ret = super
        data, = @bibrender.parse(bib)
        ret + url_note_process(data)
      end

      def url_note_process(data)
        (data[:type] == "standard" && data[:home_standard] == false &&
          !data[:uri].blank?) or return ""
        id = "_#{UUIDTools::UUID.random_create}"
        @new_ids[id] = nil
        <<~XML
          <fn id='#{id}' reference='#{id}'><p>#{@i18n.labels['availablefrom']} <span class='biburl'>#{data[:uri].gsub(/<\/?esc>/, '')}</span></p></fn>
        XML
      end

      # ISO House Style: a status footnote (withdrawn/replaced, "available
      # from", etc.) on a bibliography reference belongs on the document
      # designation, not on the [n] ordinal. Place the footnote(s) after the
      # SDO identifier rather than after the ordinal; non-standard references
      # (no designation) are left as the base renders them.
      # https://github.com/metanorma/iso-10303/issues/717
      def biblio_ref_entry_code(ordinal, ids, _standard, datefn, _bib)
        datefn = trim_footnote_gap(datefn)
        ret = esc(ids[:ordinal]) || esc(ids[:content]) || esc(ids[:metanorma]) ||
          "[#{esc ordinal.to_s}]"
        if ids[:sdo] && !ids[:sdo].empty?
          "#{prefix_bracketed_ref(ret)}#{esc ids[:sdo]}#{datefn}, "
        else
          prefix_bracketed_ref("#{ret}#{datefn}")
        end
      end

      def norm_ref_entry_code(ordinal, ids, standard, datefn, bib)
        super(ordinal, ids, standard, trim_footnote_gap(datefn), bib)
      end

      # Footnote templates end in a newline, which renders before the comma.
      def trim_footnote_gap(datefn)
        datefn.to_s.gsub(%r{</fn>\s+}, "</fn>")
      end

      include Init
    end
  end
end
end
