# The metanorma-iso validation system

Metanorma-iso validates a document against the ISO/IEC Directives, Part 2
and the ISO House Style, and reports every violation with a stable rule
code such as `ISO_29` or `ISO_63`. This page documents the machinery that
decides which rules run: the rule registry, the validation profiles, and
the document-type exemption that keeps amendment documents free of
full-standard structure findings. The sibling pages cover the rule
implementation kinds (`validation-rule-kinds.md`), the document-level
suppression attributes (`validation-suppression-authoring.md`) and the
flavour severity baselines (`validation-baselines.md`).

## Rules and codes

Every rule is a `Metanorma::Iso::Validation::Rules::Base` subclass that
declares its log key with `code "ISO_N"`, its policy documentation with a
`policy` declaration, and returns findings from `#check`. The registry
(`Metanorma::Iso::Validation::RuleRegistry`) discovers every concrete rule
class under `lib/metanorma/iso/validation/rules/` automatically; a new rule
file plus one autoload line is the whole registration. The orchestrator
(`Metanorma::Iso::Validation::ModelValidator`) runs the discovered rules
against the deserialized document model and mirrors the findings into the
converter log and the structured report.

## Validation profiles

A profile filters which rules run and configures how warnings are treated.
Profiles are composable: new profiles are new instances, no existing code
changes.

```ruby
# The built-in profiles
Metanorma::Iso.validate(xml, profile: Metanorma::Iso::Validation::Profile::DEFAULT)
Metanorma::Iso.validate(xml, profile: Metanorma::Iso::Validation::Profile::STRICT)
Metanorma::Iso.validate(xml, profile: Metanorma::Iso::Validation::Profile::PUBLICATION)

# A custom profile
profile = Metanorma::Iso::Validation::Profile.new(
  name: "ci",
  only_codes: ["ISO_5", "ISO_29", "ISO_30", "ISO_31"],
  strict_warnings: true
)
Metanorma::Iso.validate(xml, profile: profile)
```

The filters are additive: `only_codes` keeps just the named rules;
`except_codes` drops the named ones. `strict_warnings` promotes warnings to
fatal findings, so a report with warnings fails alongside reports with
errors.

The built-in profiles are:

* `DEFAULT` — every rule runs; warnings are not fatal.
* `STRICT` — every rule runs; warnings are fatal.
* `PUBLICATION` — every rule runs except the style-warning family
  (the House Style text lints), for documents whose style findings have
  already been addressed.

### Published profiles

Declarative profile files ship with the gem under
`lib/metanorma/iso/validation/profiles/` (for example `house-style.yml`,
`quality-english.yml`, `oxford-spelling.yml`). Each file declares the
`metanorma-validation-profile/1` schema and a `select:` block whose entries
pick rules by policy metadata — `mn_category`, `source` or `category` — or
directly by rule class name. Entries are disjunctive; the keys inside one
entry are conjunctive.

```yaml
schema: metanorma-validation-profile/1
profile: house-style-core
flavor: iso
select:
  - mn_category: style
    source: house_style
```

Load a published profile with `Profile.load`:

```ruby
profile = Metanorma::Iso::Validation::Profile.load("house-style-core")
Metanorma::Iso.validate(xml, profile: profile)
```

An unknown profile name or an unrecognized schema aborts the load, so an
importer pins behavior instead of drifting.

## The amendment document-type exemption

Some rules enforce the full-standard structure contract: the Scope clause
(`ISO_29`), the Normative references (`ISO_30`), the Terms and definitions
clause (`ISO_31`), the section sequencing (`ISO_28`) and the subclause-free
Scope (`ISO_39`). Amendments and technical corrigenda are not freestanding
standards and legitimately lack these elements; running the structure
contract against them produces false positives.

Such rules declare the doctypes they do not apply to with the
`exempt_doctypes` class-level DSL:

```ruby
class ScopePresenceRule < Base
  code "ISO_29"

  policy category: "Document structure",
         rule: "the document must contain a Scope clause",
         source: :directives, directives: "14.3",
         mn_category: :structure

  # Amendments and technical corrigenda are not freestanding
  # standards; the full-standard structure contract does not
  # apply to them (metanorma/metanorma-pdfa#130).
  exempt_doctypes "amendment", "technical-corrigendum"
end
```

The engine enforces the declaration at the rule-run site:
`ModelValidator` skips a rule when the document's doctype — carried on the
run's `ConverterState` — appears in the rule's `exempt_doctypes` list. A
document without a doctype exempts nothing, and rules that do not declare
the exemption run for every doctype. Declarations accumulate across calls
and the accumulated list is frozen.

The declaration is kept honest by an audit specification
(`spec/metanorma/validation/exempt_doctypes_spec.rb`): every registered
rule whose policy category is `Document structure` must declare the
amendment exemption, so a future structure rule without the declaration
fails CI. A rule author who sees that failure either adds the declaration
or reconsiders the rule's category.

## Further reading

* `docs/validation-rule-kinds.md` — the four implementation kinds and why
  the code is the interface.
* `docs/validation-suppression-authoring.md` — the document-level
  suppression attributes.
* `docs/validation-baselines.md` — the flavour severity baselines and the
  suppression resolution chain.
