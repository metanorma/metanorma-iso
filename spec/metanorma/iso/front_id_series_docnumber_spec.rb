require "spec_helper"

# A document number may be a series name (JCGM "GUM"); it must not be parsed
# as another organisation's full identifier.
RSpec.describe Metanorma::Iso do
  it "takes a letters-only docnumber as the document number" do
    xml = Asciidoctor.convert(<<~INPUT, *OPTIONS)
      = Document title
      Author
      :docfile: test.adoc
      :nodoc:
      :novalid:
      :docnumber: GUM
      :partnumber: 1
      :copyright-year: 2023
    INPUT

    expect(xml).to match(%r{<docidentifier[^>]*>ISO GUM-1})
  end
end
