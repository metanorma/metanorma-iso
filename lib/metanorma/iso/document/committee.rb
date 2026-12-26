# frozen_string_literal: true

module Metanorma
  module Iso
    module Document
      # The committees a Relaton ISO item names: the committee chain
      # reference ("TC 34/SC 4/WG 4") and the secretariat, read from the
      # committee contributors' organization subdivisions. A subdivision's
      # "full" identifier spells the whole chain; without one, each
      # subdivision's identifier is one part of the chain.
      module Committee
        module_function

        def chain(bibdata)
          parts = identifiers(committee_subdivisions(bibdata))
          parts.empty? ? nil : parts.join("/")
        end

        # The subdivision identifiers that make up a committee chain: the
        # "full" identifiers when any subdivision carries one (it spells
        # the whole chain), else each subdivision's own identifier.
        def identifiers(subdivisions)
          full = subdivisions.filter_map do |subdivision|
            Array(subdivision.identifier).find { |i| i.type.to_s == "full" }&.content
          end
          return full.uniq unless full.empty?

          subdivisions.filter_map { |subdivision| Array(subdivision.identifier).first&.content }.uniq
        end

        def secretariat(bibdata)
          Array(bibdata&.contributor).each do |contributor|
            next unless roles(contributor).any? do |role|
              descriptions(role).include?("secretariat")
            end

            Array(contributor.organization&.subdivision).each do |sub|
              next unless sub.type.to_s.casecmp("secretariat").zero?

              name = Array(sub.name).map(&:content).join
              return name unless name.empty?
            end
          end
          nil
        end

        def committee_subdivisions(bibdata)
          Array(bibdata&.contributor).filter_map do |contributor|
            next unless roles(contributor).any? do |role|
              descriptions(role).include?("committee")
            end

            Array(contributor.organization&.subdivision)
          end.flatten
        end

        def identifiers(subdivisions)
          full = subdivisions.filter_map do |subdivision|
            Array(subdivision.identifier).find { |i| i.type.to_s == "full" }&.content
          end
          return full.uniq unless full.empty?

          subdivisions.filter_map { |subdivision| Array(subdivision.identifier).first&.content }.uniq
        end

        def roles(contributor)
          Array(contributor.role)
        end

        def descriptions(role)
          Array(role.description).map(&:content)
        end

        private_class_method :committee_subdivisions, :roles, :descriptions
      end
    end
  end
end
