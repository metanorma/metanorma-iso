require "bundler"

RSpec.describe "Gemfile" do
  it "does not declare benchmark as a direct dependency" do
    gemfile = File.expand_path("../Gemfile", __dir__)
    dependencies = Bundler::Dsl.evaluate(gemfile, nil, {}).dependencies

    expect(dependencies.map(&:name)).not_to include("benchmark")
  end
end
