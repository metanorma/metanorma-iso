# frozen_string_literal: true

module Metanorma
  module Iso
    module Sts
      module Transformer
        # The ISO ids ride the shared engine derivation (metanorma-document,
        # IdGenerator: the annex letters, the terms sections, the numbered
        # figures, the anchor and dangling-target bookkeeping).
        #
        # The ISO addition is the <tbx:termEntry> id of each term section:
        # a reference to a term names the entry (guidelines 9.2.6), not the
        # section, and the id the walk issues for the entry is kept under
        # the section's id.
        class IdGenerator < Metanorma::Document::Sts::Transformer::IdGenerator
          def initialize
            super
            @term_entry_by_sec = {}
          end

          # The <tbx:termEntry> id of a term whose <term-sec> carries +sec_id+;
          # nil when +sec_id+ is not a term section.
          def term_entry_id_for(sec_id)
            @term_entry_by_sec[sec_id]
          end

          # The engine's [section id, entry id] pair, with the entry kept
          # under the section id. Idempotent with the engine's own claims:
          # the pre-registration pass claims first, the transform reads the
          # same pair.
          def term_ids(term)
            ids = super
            @term_entry_by_sec[ids[0]] = ids[1] if ids[0] && ids[1]
            ids
          end
        end
      end
    end
  end
end
