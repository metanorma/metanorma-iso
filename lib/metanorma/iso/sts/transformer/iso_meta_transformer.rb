# frozen_string_literal: true

module Metanorma
  module Iso
    module Sts
      class Transformer::IsoMetaTransformer < Transformer::Base
        include Transformer::ContentText

        # Maps IsoDocument doctype values to the abbreviated forms used
        # inside <std-ident><doc-type> per the IEC/ISO Coding Guidelines.
        DOC_TYPE_MAP = {
          "international-standard" => "IS",
          "technical-specification" => "TS",
          "technical-report" => "TR",
          "publicly-available-specification" => "PAS",
          "international-workshop-agreement" => "IWA",
          "guide" => "GUIDE",
          "amendment" => "Amd",
          "technical-corrigendum" => "TCor",
          "committee-document" => "CD",
          "recommendation" => "R",
        }.freeze

        # Emits a <std-meta> block (NisoSts::MetadataStd) per the IEC/ISO
        # Coding Guidelines ed. 2.1 §4.3.2 ISO profile: title-wrap per
        # language, proj-id, release-version, std-ident, std-org
        # (std-org-abbrev), content-language, std-ref dated/undated,
        # doc-ref, release-date, comm-ref, secretariat, ics, permissions.
        # Children attach in the XSD sequence order (the model's mapping
        # is ordered — setter call order is the serialization order).
        def transform(bibdata)
          return Transformer::ModelBuilder.metadata_std unless bibdata

          Transformer::ModelBuilder.metadata_std do |m|
            title_wraps_for(bibdata).each { |tw| m.title_wrap tw }
            pid = proj_id_for(bibdata)
            m.proj_id = pid if pid
            rv = release_version_for(bibdata)
            m.release_version = Transformer::ModelBuilder.release_version(content: rv) if rv
            m.std_ident = std_ident_for(bibdata) if std_ident_for(bibdata)
            org = std_org_for(bibdata)
            m.std_org = [org] if org
            m.content_language = [primary_language(bibdata)].compact
            std_refs_for(bibdata).each { |sr| m.std_ref sr }
            m.doc_ref = doc_ref_for(bibdata) if doc_ref_for(bibdata)
            release_dates_for(bibdata).each { |rd| m.release_date rd }
            m.comm_ref = comm_ref_for(bibdata) if comm_ref_for(bibdata)
            m.secretariat = secretariat_for(bibdata) if secretariat_for(bibdata)
            ics_codes_for(bibdata).each { |i| m.ics i }
            permissions_for(bibdata).each { |p| m.permissions p }
          end
        end

        private

        def title_wraps_for(bibdata)
          wraps = []

          languages_for(bibdata).each do |lang|
            intro_text = title_text_for(bibdata, lang, "title-intro")
            main_text = title_text_for(bibdata, lang, "title-main")
            compl_text = title_text_for(bibdata, lang, "title-part")

            if intro_text.nil? && main_text.nil? && compl_text.nil?
              main_text = title_text_for(bibdata, lang, "main")
            end
            next if intro_text.nil? && main_text.nil? && compl_text.nil?

            tw = Transformer::ModelBuilder.title_wrap(lang: lang) do |t|
              t.intro = intro_text if intro_text
              t.main = main_text if main_text
              t.compl = Transformer::ModelBuilder.title_compl(content: [compl_text]) if compl_text

              full_text = [intro_text, main_text, compl_text].compact.join(" — ")
              if full_text && !full_text.empty?
                t.full = Transformer::ModelBuilder.title_full(content: [full_text])
              end
            end

            wraps << tw
          end

          wraps
        end

        def title_text_for(bibdata, lang, type)
          title = Array(bibdata.title).find do |t|
            (lang.nil? || t.language == lang) && title_type_matches?(t, type)
          end
          return nil unless title

          text = title.content.to_s.strip
          text.empty? ? nil : text
        end

        # An untyped title is the main title.
        def title_type_matches?(title, type)
          return title.type.nil? || title.type == "main" if type == "main"

          title.type == type
        end

        # <proj-id> — the project number ("ISO 19135"), typed ProjId.
        def proj_id_for(bibdata)
          pn = project_number_for(bibdata)
          return nil unless pn

          Transformer::ModelBuilder.proj_id(content: pn)
        end

        # <std-org std-org-type="sdo"><std-org-abbrev>ISO</std-org-abbrev>
        # per the guidelines ed. 2.1 §4.3.2 example.
        def std_org_for(bibdata)
          abbrev = publisher_for(bibdata)
          return nil unless abbrev

          Transformer::ModelBuilder.std_org(std_org_type: "sdo", abbrev: abbrev)
        end

        # <std-ident> in NISO STS v1.2: all children are bare strings.
        def std_ident_for(bibdata)
          originator = publisher_for(bibdata)
          doc_type = doctype_abbreviation(bibdata)
          doc_number = bibdata.docnumber
          part_number = part_number_from(bibdata)
          edition = edition_text_for(bibdata)
          version = version_text_for(bibdata)

          return nil if originator.nil? && doc_type.nil? && doc_number.nil? &&
                        part_number.nil? && edition.nil? && version.nil?

          Transformer::ModelBuilder.standard_identification(
            originator: originator,
            doc_type: doc_type,
            doc_number: doc_number,
            edition: edition,
            version: version,
            part_number: part_number,
          )
        end

        def std_refs_for(bibdata)
          refs = []

          ref_text = primary_identifier_text(bibdata)
          return refs unless ref_text && !ref_text.empty?

          refs << Transformer::ModelBuilder.standard_ref(type: "dated", value: ref_text)

          undated = undated_ref(ref_text)
          if undated != ref_text
            refs << Transformer::ModelBuilder.standard_ref(type: "undated", value: undated)
          end

          refs
        end

        # <doc-ref> per the guidelines ed. 2.1 §4.3.2 example — the dated
        # identifier with the language code, e.g. "ISO/FDIS 19135:2025(E)"
        # ("ISO/DIS 9512(E)"). Bare STRING on MetadataStd.
        def doc_ref_for(bibdata)
          ref_text = primary_identifier_text(bibdata)
          return nil unless ref_text && !ref_text.empty?

          lang = primary_language(bibdata)
          "#{ref_text}(#{lang.to_s[0].upcase})"
        end

        # <release-date> is typed on MetadataStd. One per released date.
        def release_dates_for(bibdata)
          dates = []

          Array(bibdata.date).each do |d|
            next unless d.type == "released"

            date_val = d.at&.to_s || d.text
            dates << Transformer::ModelBuilder.release_date(content: date_val.to_s) if date_val
          end

          dates
        end

        # <comm-ref> is a bare STRING on MetadataIso: the committee chain.
        # A subdivision's "full" identifier spells the whole chain
        # (TC 34/SC 4/WG 4), so the deepest one is the chain; where the
        # identifiers carry only their own code, join them.
        def comm_ref_for(bibdata)
          parts = committee_subdivisions(bibdata).filter_map do |sub|
            identifiers = Array(sub.identifier)
            (identifiers.find { |i| i.type == "full" } || identifiers.first)&.content
          end
          return nil if parts.empty?

          deepest = parts.last
          parts.all? { |part| deepest.include?(part) } ? deepest : parts.join("/")
        end

        # <secretariat> is a bare STRING on MetadataIso.
        def secretariat_for(bibdata)
          Array(bibdata.contributor).each do |contributor|
            next unless Array(contributor.role).any? { |role| Array(role.description).map(&:content).include?("secretariat") }

            Array(contributor.organization&.subdivision).each do |sub|
              next unless sub.type.to_s.casecmp("secretariat").zero?

              name = Array(sub.name).map(&:content).join
              return name unless name.empty?
            end
          end
          nil
        end

        def committee_subdivisions(bibdata)
          Array(bibdata.contributor).filter_map do |contributor|
            next unless Array(contributor.role).any? { |role| Array(role.description).map(&:content).include?("committee") }

            Array(contributor.organization&.subdivision)
          end.flatten
        end

        def ics_codes_for(bibdata)
          Array(bibdata.ext&.ics).filter_map(&:code)
        end

        def permissions_for(bibdata)
          perms = []

          Array(bibdata.copyright).each do |cr|
            year = cr.from.to_s
            holder = copyright_holder_for(cr)
            holder_text = holder.is_a?(Array) ? holder.first : holder
            statement = year.empty? || holder_text.nil? ? nil : "© #{year} #{holder_text}"

            perms << Transformer::ModelBuilder.permissions(
              copyright_statement: statement,
              year: year,
              holder: holder,
            )
          end

          perms
        end

        def copyright_holder_for(copyright)
          names = Array(copyright.owner).filter_map do |owner|
            org = owner.organization
            next unless org

            text = localized_text(org.name) || org.abbreviation&.content
            text&.strip
          end
          names.empty? ? nil : names
        end

        def localized_text(name)
          Array(name).filter_map(&:content).first
        end

        def publisher_for(bibdata)
          publisher = Array(bibdata.contributor).find do |contributor|
            Array(contributor.role).any? { |role| role.type.to_s.include?("publisher") }
          end
          return "ISO" unless publisher

          abbr_text = publisher.organization&.abbreviation&.content
          abbr_text.nil? || abbr_text.empty? ? "ISO" : abbr_text
        end

        def doctype_abbreviation(bibdata)
          value = ::Metanorma::Iso::Document::Doctype.code(bibdata)
          return nil if value.nil?

          DOC_TYPE_MAP[value] || value
        end

        def release_version_for(bibdata)
          stage = ::Metanorma::Iso::Document::Stage.of(bibdata)
          return nil unless stage

          stage_val = stage.content.to_s.strip
          abbrev = stage.abbreviation

          case stage_val
          when "60" then "IS"
          when "50" then "FDIS"
          when "40" then "DIS"
          when "30" then "CD"
          when "20" then "WD"
          else abbrev
          end
        end

        def project_number_for(bibdata)
          bibdata.ext&.structuredidentifier&.project_number&.content
        end

        def part_number_from(bibdata)
          part = bibdata.ext&.structuredidentifier&.project_number&.part
          part&.to_s
        end

        def edition_text_for(bibdata)
          edition = bibdata.edition
          return nil unless edition

          text = edition.content.to_s.strip
          text.empty? ? edition.number.to_s : text
        end

        def version_text_for(bibdata)
          version = Array(bibdata.version).first
          return nil unless version

          text = version.content.to_s.strip
          text.empty? ? "1" : text
        end

        def languages_for(bibdata)
          langs = Array(bibdata.language).map(&:to_s)
          langs.empty? ? ["en"] : langs
        end

        def primary_language(bibdata)
          languages_for(bibdata).first
        end

        # The dated document identifier as rendered for its type.
        def primary_identifier_text(bibdata)
          identifiers = Array(bibdata.docidentifier)
          primary = identifiers.find { |di| di.type == "ISO" || di.type.nil? || di.type == "std" } ||
                    identifiers.first
          primary&.content
        end

        def undated_ref(ref)
          ref.sub(/:\d{4}$/, "")
        end
      end
    end
  end
end
