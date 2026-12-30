# frozen_string_literal: true

require "isoics"
require "date"
require "relaton/iso"

module Metanorma
  module Iso
    module Document
      class Builder
        # The ISO bibliographic record: the Relaton ISO item built from the
        # document attributes — titles per language, the document identifiers
        # as Pubid identifiers (Relaton renders each identifier type from
        # it), stage and stagename, contributors (author, committees,
        # approval agency, secretariat, publisher), copyright, dates, sources,
        # keywords, relations, ICS and the ISO extension.
        class Bibdata
          B = ::Relaton::Bib

          DATETYPES = %w[
            published accessed created implemented obsoleted confirmed updated
            corrected issued circulated unchanged received vote-started
            vote-ended announced
          ].freeze

          # Document type attribute value -> pubid type code.
          TYPE_CODES = {
            directive: "dir", "technical-report": "tr", guide: "guide",
            "technical-specification": "ts",
            "publicly-available-specification": "pas",
            "committee-document": "tc", recommendation: "rec",
          }.freeze

          DEFAULT_DOCTYPE = "international-standard"

          LANGUAGE_SINGLE_CHAR = {
            "en" => "E", "fr" => "F", "ru" => "R",
            "ar" => "A", "es" => "S", "de" => "D",
          }.freeze

          # The committee attributes that describe the document's committees.
          COMMITTEE_TYPES = %w(technical-committee subcommittee workgroup).freeze

          COMMITTEE_CODES = {
            "technical-committee" => "TC", "subcommittee" => "SC",
            "workgroup" => "WG",
          }.freeze

          # The ISO extension renders without a schema-version attribute in
          # legacy ISO bibdata (the flavor's schema version belongs to the
          # relaton index, not the document's semantic XML).
          class IsoExt < ::Relaton::Iso::Ext
            def get_schema_version = nil
          end

          # The subdivision as the legacy semantic XML carries it: a
          # present-but-empty `*-type:` attribute renders `subtype=""`.
          class Subdivision < ::Relaton::Bib::Subdivision
            xml do
              map_attribute "subtype", to: :subtype, render_empty: true
            end
          end

          RELATION_TYPES = %w(
            part-of translated-from obsoletes successor-of manifestation-of
            related annotation-of has-draft
          ).freeze

          # The relation attributes whose type is derived from another
          # relation, with the description the legacy front end records for
          # them. Order matches the legacy relaton_relation_descriptions
          # hash.
          RELATION_ALIASES = {
            "amends" => "updates",
            "revises" => "updates",
            "replaces" => "obsoletes",
            "supersedes" => "obsoletes",
            "corrects" => "updates",
            "informatively-cited-in" => "isCitedIn",
            "informatively-cites" => "cites",
            "normatively-cited in" => "isCitedIn",
            "normatively-cites" => "cites",
            "identical-adopted-from" => "adoptedFrom",
            "modified-adopted-from" => "adoptedFrom",
            "related-directive" => "related",
            "related-mandate" => "related",
          }.freeze

          def self.build(node, converter: nil)
            new(node, converter).build
          end

          def initialize(node, converter)
            @node = node
            @converter = converter
          end

          def build
            ext = extension
            ext.schema_version = nil
            item = ::Relaton::Iso::ItemData.new(
              type: "standard",
              title: titles,
              docidentifier: identifiers,
              docnumber: attr("docnumber"),
              contributor: contributors,
              language: [attr("language") || "en"],
              script: [attr("script") || Metanorma::Utils.default_script(attr("language"))],
              status: status,
              copyright: copyright,
              date: dates,
              source: sources,
              edition: edition,
              version: version,
              keyword: keywords,
              relation: relations,
              ext: ext,
            )
            # ItemData #initialize assigns the model schema version; legacy
            # ISO bibdata carries no schema-version attribute.
            item.schema_version = nil
            item
          end

          private

          def attr(name)
            @node.attr(name)
          end

          def amendment?
            %w(amendment technical-corrigendum).include?(doctype)
          end

          # ---- titles ----

          def titles
            title_languages.each_with_object([]) do |lang, list|
              next unless attr("title-main-#{lang}")

              add_title(list, full_title(lang), lang, "main")
              %w(intro main part complementary).each do |component|
                text = attr("title-#{component}-#{lang}") or next
                add_title(list, text, lang, "title-#{component}")
              end
              add_title(list, attr("title-amendment-#{lang}"), lang, "title-amd") if amendment?
              { "addendum" => "add", "supplement" => "sup", "extract" => "ext" }.each do |part, abbr|
                next unless attr("#{part}-number")

                add_title(list, attr("title-#{part}-#{lang}"), lang, "title-#{abbr}")
              end
              add_title_prefixes(list, lang)
            end
          end

          # The numeric title prefixes (Part 1, AMENDMENT 2, ...): the i18n
          # `title_prefixes` templates populated with the document's
          # part/amendment/corrigendum/addendum/supplement/extract numbers.
          def add_title_prefixes(list, lang)
            {
              "part" => partnumber,
              "amendment" => attr("amendment-number"),
              "corrigendum" => attr("corrigendum-number"),
              "addendum" => attr("addendum-number"),
              "supplement" => attr("supplement-number"),
              "extract" => attr("extract-number"),
            }.each do |key, value|
              next if value.nil? || value.to_s.empty?

              template = title_prefix_template(key, lang) or next
              add_title(list,
                        template.gsub(/\{\{\s*var1\s*\}\}/, value.to_s),
                        lang, "title-#{key}-prefix")
            end
          end

          def title_prefix_template(key, lang)
            ::Metanorma::Document::Builder::Labels.default.nested_label(
              ["title_prefixes", key], language: lang
            )
          end

          def add_title(list, text, language, type)
            return unless text && !text.empty?

            list << B::Title.new(type: type,
                                 content: smartformat(text.to_s),
                                 language: language)
          end

          def smartformat(text)
            return Metanorma::Utils.smartformat(text) unless
              attr("smartquotes") == "false"

            ::Metanorma::Document::Builder::Source::AsciiDoc
              .replacements(text)
              .gsub(/(?<=\p{Alnum})\u2019(?=\p{Alpha})/, "'")
          end

          # The full main title: the title components joined with " -- ".
          def full_title(lang)
            title, intro, part, amd, add, sup, ext = title_components(lang)
            [intro, title, part, amd, add, sup, ext].compact.join(" -- ")
          end

          def title_components(lang)
            title = attr("title-main-#{lang}")
            intro = attr("title-intro-#{lang}")
            part = attr("title-part-#{lang}") || attr("title-complementary-#{lang}")
            amd = amendment? && attr("title-amendment-#{lang}")
            add = attr("addendum-number") && attr("title-addendum-#{lang}")
            sup = attr("supplement-number") && attr("title-supplement-#{lang}")
            ext = attr("extract-number") && attr("title-extract-#{lang}")
            [title, intro, part, amd, add, sup, ext].map do |text|
              text.is_a?(String) && !text.empty? ? text : nil
            end
          end

          # The languages carrying titles: exactly the languages the document
          # states a title component for, in first-appearance order.
          def title_languages
            @node.attributes.keys
                .grep(/\Atitle-(?:intro|main|part|complementary)-/)
                .map { |a| a.sub(/\Atitle-(?:intro|main|part|complementary)-/, "") }
                .uniq
          end

          # ---- identifiers ----

          def identifiers
            list = if attr("docidentifier")
                     [docidentifier(attr("docidentifier"), "ISO", primary: true)]
                   elsif primary_identifier?
                     identifiers_for_document
                   else
                     []
                   end
            list + other_identifiers
          end

          def primary_identifier?
            (!amendment? && attr("docnumber")) || attr("adopted-from") ||
              (amendment? && attr("updates"))
          end

          def identifiers_for_document
            cen? ? [docidentifier(cen_identifier, "CEN", primary: true)] : iso_identifiers
          end

          def iso_identifiers
            pubid = pubid_identifier
            list = [docidentifier(pubid, "ISO", primary: true),
                    docidentifier(pubid, "iso-reference"),
                    docidentifier(pubid, "URN")]
            unless amendment?
              list << docidentifier(pubid, "iso-undated")
              list << docidentifier(with_lang_pubid_identifier, "iso-with-lang")
            end
            list
          end

          # A document identifier: the Pubid identifier is the content, and
          # Relaton renders it per identifier type.
          def docidentifier(content, type, primary: nil)
            ::Relaton::Iso::Docidentifier.new(type: type, content: content, primary: primary)
          end

          def other_identifiers
            list = []
            Array(split_csv(attr("tc-docnumber"))).each { |n| list << docidentifier(n, "iso-tc") }
            list << B::Docidentifier.new(type: "ISBN", content: attr("isbn")) if attr("isbn")
            list << B::Docidentifier.new(type: "ISBN10", content: attr("isbn10")) if attr("isbn10")
            Array(split_csv(attr("docidentifier-additional"))).each do |entry|
              type, value = entry.split(":", 2)
              list << B::Docidentifier.new(type: type, content: value)
            end
            list
          end

          # ---- the Pubid identifier ----

          def pubid_identifier
            @pubid_identifier ||= build_pubid
          end

          # The long-form language rendering ("(en)") used by iso-with-lang.
          def with_lang_pubid_identifier
            @with_lang_pubid_identifier ||= build_pubid(:long)
          end

          def build_pubid(lang_form = :short)
            klass = Pubid::Iso.locate_type(type_code) ||
                    Pubid::Iso::Identifiers::InternationalStandard
            klass.new(**pubid_attributes(lang_form))
          end

          def pubid_attributes(lang_form = :short)
            attrs = {}
            number = attr("docnumber").to_s
            attrs[:number] = number unless number.empty?
            attrs[:part] = partnumber if partnumber
            attrs[:date] = Pubid::Components::Date.new(year: year) if year
            attrs[:publisher] = publisher_component
            attrs[:copublishers] = copublisher_components unless copublisher_components.empty?
            attrs[:languages] = pubid_languages(lang_form)
            attrs[:typed_stage] = typed_stage if typed_stage && stage_code != "60.60"
            iteration = attr("iteration").to_s
            unless iteration.empty?
              attrs[:stage_iteration] = Pubid::Components::Iteration.new(number: iteration)
            end
            base = base_identifier
            if base
              attrs[:base] = base
              attrs[:number] = family_document_number
              attrs.delete(:part)
            end
            attrs
          end

          def type_code
            return "amd" if attr("amendment-number")
            return "add" if attr("addendum-number")
            return "suppl" if attr("supplement-number")
            return "ext" if attr("extract-number")
            return "cor" if attr("corrigendum-number")

            TYPE_CODES[doctype.to_sym] || "is"
          end

          def doctype
            value = attr("doctype")&.gsub(/\s+/, "-")&.downcase
            return DEFAULT_DOCTYPE if value.nil? || value.empty? || value == "article"

            ::Relaton::Iso::Doctype::TYPES.include?(value) ? value : DEFAULT_DOCTYPE
          end

          # The part number as the source wrote it, including any subparts
          # ("1", "2-2", "29110-5-1-1"): Pubid models the part number as one
          # value and splits it into part and subpart itself on parse.
          def partnumber
            value = attr("partnumber").to_s
            value.empty? ? nil : value
          end

          def year
            @year ||= begin
              value = attr("copyright-year") || attr("updated-date") || attr("published-date")
              value.to_s[/\d{4}/] || Date.today.year.to_s
            end
          end

          def publishers
            @publishers ||= (attr("publisher_abbr") || attr("publisher") || default_publisher)
                             .split(/[;,]/).map(&:strip).map { |p| organization_abbreviation(p) }
          end

          def publisher_component
            Pubid::Iso::Components::Publisher.new(
              publisher: publishers.first,
              copublisher: publishers[1..] || [],
            )
          end

          def copublisher_components
            @copublisher_components ||= (publishers[1..] || []).map do |copublisher|
              Pubid::Iso::Components::Publisher.new(publisher: copublisher)
            end
          end

          def pubid_languages(lang_form = :short)
            language = attr("language") || "en"
            original = if lang_form == :long
                         language
                       else
                         LANGUAGE_SINGLE_CHAR[language] || language
                       end
            [Pubid::Components::Language.new(code: language, original_code: original)]
          end

          def cen?
            /\AC?EN/.match?(publishers.first.to_s)
          end

          def cen_identifier
            attrs = {}
            number = attr("docnumber").to_s
            attrs[:number] = number unless number.empty?
            attrs[:part] = partnumber if partnumber
            attrs[:date] = Pubid::Components::Date.new(year: year) if year
            attrs[:typed_stage] = Pubid::CenCenelec.all_typed_stages.find do |stage|
              stage.harmonized_stages&.include?(stage_code)
            end
            Pubid::CenCenelec::Identifiers::EuropeanNorm.new(**attrs.compact)
          end

          # The number of an amendment-family document (the amendment,
          # corrigendum, addendum, supplement or extract number).
          def family_document_number
            attr("amendment-number") || attr("corrigendum-number") ||
              attr("addendum-number") || attr("supplement-number") ||
              attr("extract-number")
          end

          # The base document of an amendment-family document.
          def base_identifier
            orig = attr("updates") || attr("adopted-from") or return nil
            return nil unless family_document_number

            Pubid::Iso::Identifier.parse(orig).tap do |id|
              id.edition ||= Pubid::Components::Edition.new(number: 1)
            end
          rescue StandardError
            nil
          end

          # The typed stage of the document's type family at the document's
          # harmonized stage code.
          def typed_stage
            return @typed_stage if defined?(@typed_stage)

            @typed_stage = nil
            unless cen?
              @typed_stage = Pubid::Iso.all_typed_stages.find do |stage|
                stage.harmonized_stages&.include?(stage_code) &&
                  stage.type_code.to_s == type_code
              end
            end
            @typed_stage
          end

          # ---- status ----

          def stage
            @stage ||= begin
              value = attr("status")
              value = attr("docstage") if value.nil? || value.empty?
              value.nil? || value.empty? ? "60" : value
            end
          end

          def substage
            @substage ||= begin
              value = attr("docsubstage")
              value.nil? || value.empty? ? (stage == "60" ? "60" : "00") : value
            end
          end

          def stage_code
            "#{stage}.#{substage}"
          end

          def stage_abbreviation
            abbreviation = attr("docstage-abbrev")
            abbreviation ||= typed_stage&.abbr&.find { |a| !a.to_s.empty? }&.to_s
            abbreviation&.upcase&.sub(/\AIS /, "")
          end

          def stagename
            typed_stage&.name
          end

          def status
            B::Status.new(
              stage: B::Status::Stage.new(content: stage, abbreviation: stage_abbreviation),
              substage: B::Status::Stage.new(content: substage),
              iteration: attr("iteration"),
            )
          end

          # ---- contributors ----

          def contributors
            list = []
            if attr("corporate-author")
              list.concat(organizational_contributors("corporate-author", "author"))
            else
              list << contributor("author", organization: organization(default_publisher))
            end
            list.concat(committee_contributors(agency: corporate_agency, approval: false))
            list << contributor("authorizer", description: "Agency",
                                                 organization: organization(approval_agency))
            list.concat(secretariat_contributor)
            list.concat(organizational_contributors(%w(publisher pub), "publisher",
                                                     default: default_publisher))
            list.concat(committee_contributors(agency: approval_agency, approval: true))
            list.concat(organizational_contributors("sponsor", "enabler"))
            list.concat(organizational_contributors("authorizer", "authorizer"))
            list
          end

          def default_publisher
            "ISO"
          end

          def corporate_agency
            attr("corporate-author") || attr("publisher") || default_publisher
          end

          def approval_agency
            attr("approval-agency") || default_publisher
          end

          def organizational_contributors(sources, role, default: nil)
            source = Array(sources).find { |name| attr(name) }
            names = source ? Array(split_csv(attr(source))) : [default]
            names.compact.map { |name| contributor(role, organization: organization(name)) }
          end

          def secretariat_contributor
            return [] unless attr("secretariat")

            [committee_contributor(default_publisher, ["secretariat"],
                                   role: "author", description: "secretariat")]
          end

          # The committee chain the document states: each stated group
          # (technical committee, subcommittee, workgroup — the approval
          # variants for approvals) becomes a subdivision, in order; the
          # chain's first identifier list also carries the full committee
          # identifier ("JTC 1/SC 34"; the agency prefix is omitted for the
          # default publisher).
          def committee_contributors(agency:, approval:)
            types = if approval && attr("approval-technical-committee-number")
                      %w(approval-technical-committee approval-subcommittee
                         approval-workgroup)
                    else
                      COMMITTEE_TYPES
                    end
            stated = types.select { |t| committee_stated?(t) }
            return [] if stated.empty?

            role = approval ? "authorizer" : "author"
            [committee_contributor(agency, stated, role: role,
                                                 description: "committee")]
          end

          # A group is stated when the document carries either its name or
          # its number attribute, even empty (the empty committee is then
          # filtered out of the subdivisions).
          def committee_stated?(type)
            !attr(type).nil? || !attr("#{type}-number").nil?
          end

          # A committee contributor: the agency organization with the stated
          # committees as its subdivisions.
          def committee_contributor(agency, types, role:, description:)
            abbreviation = organization_abbreviation(agency)
            subdivisions = types.filter_map { |type| committee_subdivision(type) }
            add_full_committee_identifier(subdivisions, abbreviation)
            contributor(
              role, description: description,
                    organization: B::Organization.new(
                      name: [B::TypedLocalizedString.new(content: organization_name(abbreviation))],
                      abbreviation: B::LocalizedString.new(content: abbreviation),
                      subdivision: subdivisions,
                    ),
            )
          end

          def committee_subdivision(type)
            kind = type.sub(/\Aapproval-/, "")
            name = attr(type).to_s
            identifier = committee_identifier(type, kind)
            return nil if committee_filtered?(name, identifier)

            attributes = {
              type: kind.tr("-", " ").capitalize,
              subtype: committee_subtype(type, kind),
              identifier: identifier,
            }
            unless name.empty?
              attributes[:name] =
                [B::TypedLocalizedString.new(content: name)]
            end
            Subdivision.new(**attributes)
          end

          # An unnamed committee carrying no number, or only the bare
          # default code (TC/SC/WG), is not a stated committee.
          def committee_filtered?(name, identifier)
            return false unless name.empty?
            return true if identifier.empty?

            %w(WG TC SC).include?(identifier.first.content.to_s)
          end

          def add_full_committee_identifier(subdivisions, agency)
            ids = subdivisions.filter_map do |subdivision|
              Array(subdivision.identifier).first&.content
            end
            return if ids.empty?

            prefix = agency == default_publisher ? "" : "#{agency} "
            first = subdivisions.first
            first.identifier = Array(first.identifier) +
              [B::OrganizationType::Identifier.new(
                content: "#{prefix}#{ids.join('/')}", type: "full",
              )]
          end

          def committee_subtype(type, kind)
            value = attr("#{type}-type")
            value.nil? ? COMMITTEE_CODES[kind] : value
          end

          def committee_identifier(type, kind)
            number = attr("#{type}-number")
            return [] if number.nil? || number.empty?

            prefix = attr("#{type}-type")
            prefix = COMMITTEE_CODES[kind] if prefix.nil?
            prefix = "" if prefix == "Other"
            code = "#{prefix} #{number}".strip
            code.empty? ? [] : [B::OrganizationType::Identifier.new(content: code)]
          end

          def contributor(role, organization: nil, description: nil)
            B::Contributor.new(
              role: [B::Contributor::Role.new(
                type: role,
                description: description ? [B::LocalizedMarkedUpString.new(content: description)] : [],
              )],
              organization: organization,
            )
          end

          # ---- organizations: the Relaton organization register is the
          # single source of organization names and abbreviations ----

          def organization(name)
            abbreviation = organization_abbreviation(name)
            B::Organization.new(
              name: [B::TypedLocalizedString.new(content: organization_name(abbreviation))],
              abbreviation: B::LocalizedString.new(content: abbreviation),
            )
          end

          def organization_abbreviation(name)
            record = organization_record(name)
            abbreviation = record&.abbreviation&.to_s
            abbreviation.nil? || abbreviation.empty? ? name.to_s : abbreviation
          end

          def organization_name(abbreviation)
            record = organization_record(abbreviation)
            name = record&.name&.to_s
            name.nil? || name.empty? ? abbreviation.to_s : name
          end

          def organization_record(name)
            Relaton.organization(name.to_s)
          rescue StandardError
            nil
          end

          # ---- copyright, dates, sources, edition, version, keywords ----

          def copyright
            holder = %w(copyright-holder publisher pub).find { |name| attr(name) }
            names = holder ? Array(split_csv(attr(holder))) : []
            names = [default_publisher] if names.empty?
            names.map do |name|
              B::Copyright.new(
                from: (attr("copyright-year") || Date.today.year).to_s,
                owner: [B::ContributionInfo.new(organization: organization(name))],
              )
            end
          end

          def dates
            list = DATETYPES.filter_map do |type|
              value = attr("#{type}-date")
              B::Date.new(type: type, at: value) if value
            end
            @node.attributes.each_key do |name|
              next unless name == "date" || /\Adate_\d+\z/.match?(name)

              type, value = attr(name).to_s.split(/ /, 2)
              list << B::Date.new(type: type, at: value) if type
            end
            list << B::Date.new(type: "updated", at: attr("revdate")) if attr("revdate")
            list
          end

          def sources
            list = []
            list << B::Uri.new(content: attr("uri")) if attr("uri")
            list << B::Uri.new(type: "doi", content: attr("doi")) if attr("doi")
            %w(xml html pdf doc relaton).each do |type|
              list << B::Uri.new(type: type, content: attr("#{type}-uri")) if attr("#{type}-uri")
            end
            list
          end

          def edition
            value = attr("edition")
            value && !value.empty? ? B::Edition.new(content: value) : nil
          end

          def version
            draft = attr("version")
            draft = attr("draft") if draft.nil? || draft.to_s.empty?
            draft = attr("revdate") if draft.nil? || draft.to_s.empty?
            return nil if draft.nil? || draft.to_s.empty?

            B::Version.new(content: draft)
          end

          def keywords
            Array(split_csv(attr("keywords"))).map do |keyword|
              B::Keyword.new(vocab: [B::LocalizedString.new(content: keyword)])
            end
          end

          # ---- relations ----

          def relations
            list = []
            RELATION_TYPES.each do |type|
              docs = attr(type) or next
              docs.split(/;\s*/).each do |doc|
                list << relation(type, doc, nil)
              end
            end
            RELATION_ALIASES.each do |attribute, type|
              docs = attr(attribute) or next
              docs.split(/;\s*/).each do |doc|
                list << relation(type, doc, attribute.tr("-", " "))
              end
            end
            list
          end

          def relation_type(type)
            type.sub(/-by$/, "By").sub(/-of$/, "Of").sub(/-from$/, "From")
              .sub(/-in$/, "In").sub(/^has-([a-z])/) { "has#{$1.upcase}" }
          end

          def relation(type, doc, description)
            id, title = doc.split(/,\s*/)
            bibitem = relation_item(id) || ::Relaton::Iso::ItemData.new(
              docidentifier: [B::Docidentifier.new(content: id)],
              title: [B::Title.new(content: title || "--")],
            )
            ::Relaton::Iso::Relation.new(
              type: type,
              description: description,
              bibitem: bibitem,
            )
          end

          # The legacy relation fetch resolves the cited identifier through
          # the Relaton database when a record is available, falling back to
          # the bare citation record otherwise.
          def relation_item(code)
            db = @converter&.bibdb or return nil
            item = db.fetch(code.to_s, nil, {})
            item && smartformat_relation_item(item)
          rescue StandardError
            nil
          end

          def smartformat_relation_item(item)
            Array(item.title).each { |title| smartformat_relation_field(title) }
            Array(item.abstract).each { |abstract| smartformat_relation_field(abstract) }
            Array(item.relation).each do |relation|
              smartformat_relation_item(relation.bibitem) if relation.bibitem
            end
            item
          end

          def smartformat_relation_field(field)
            content = field.content
            return unless content.is_a?(String)

            formatted = Metanorma::Utils::SmartFormat.apply(content)
            if attr("smartquotes") == "false"
              formatted = formatted
                .gsub(/(?<=\p{Alnum})\u2019(?=\p{Alpha})/, "'")
            end
            field.content = formatted unless formatted == content
          end

          # ---- extension ----

          def extension
            IsoExt.new(
              doctype: ::Relaton::Iso::Doctype.new(content: doctype),
              subdoctype: attr("docsubtype"),
              flavor: "iso",
              ics: ics_entries,
              structuredidentifier: structured_identifier,
              stagename: stagename_element,
              horizontal: boolean_attribute("horizontal"),
              updates_document_type: (doctype_value(attr("updates-document-type")) if amendment?),
              fast_track: boolean_attribute("fast-track"),
              price_code: attr("price-code"),
            )
          end

          def stagename_element
            name = stagename
            return nil if name.nil? || name.empty?

            ::Relaton::Iso::Stagename.new(abbreviation: stage_abbreviation, content: name)
          end

          def doctype_value(value)
            return nil if value.nil?

            ::Relaton::Iso::Doctype::TYPES.include?(value) ? value : nil
          end

          def boolean_attribute(name)
            value = attr(name)
            return nil if value.nil?

            !%w(false 0).include?(value.to_s)
          end

          def ics_entries
            Array(split_csv(attr("library-ics"))).map do |code|
              B::ICS.new(code: code, text: Isoics.fetch(code).description)
            rescue StandardError
              B::ICS.new(code: code)
            end
          end

          def structured_identifier
            return nil unless attr("docnumber")

            ::Relaton::Iso::StructuredIdentifier.new(
              project_number: ::Relaton::Iso::ProjectNumber.new(
                content: prefixed_project_number,
                part: partnumber,
                amendment: attr("amendment-number"),
                corrigendum: attr("corrigendum-number"),
                origyr: attr("created-date"),
              ),
            )
          end

          # Legacy ISO cleanup prefixes the project number with the publisher
          # abbreviations ("ISO 99999") unless an amendment-family document.
          def prefixed_project_number
            number = attr("docnumber").to_s
            return number if amendment? || %w(addendum supplement extract).include?(doctype)

            prefix = publishers.join("/")
            separator = number.start_with?("/") ? "" : " "
            "#{prefix}#{separator}#{number}"
          end

          def split_csv(value)
            return nil if value.nil? || value.empty?

            value.split(/,\s*/).map(&:strip).reject(&:empty?)
          end
        end
      end
    end
  end
end
