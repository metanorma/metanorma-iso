# frozen_string_literal: true

require_relative "../bin/lane_check"

RSpec.describe LaneCheck do
  let(:runner) { instance_spy(LaneCheck::Runner) }
  let(:gate) { LaneCheck::Gate.new("base", runner: runner, output: StringIO.new) }
  let(:paths) do
    { "spec/new_spec.rb" => "spec/lane_check_spec.rb", "spec/extra_spec.rb" => nil }
  end

  def failure(path = "spec/new_spec.rb")
    { "id" => "./#{path}[1:2]", "description" => "renders text",
      "exception" => { "class" => "ArgumentError" } }
  end

  before do
    changes = instance_double(LaneCheck::Changes, paths: paths)
    allow(LaneCheck::Changes).to receive(:new).and_return(changes)
    allow(runner).to receive(:with_base).and_yield(Dir.pwd)
    allow(runner).to receive_messages(rspec: [], rubocop: {})
  end

  it "runs each file separately in order", :aggregate_failures do
    expect(gate.pass?).to be(true)
    expect(runner).to have_received(:rspec).with(".", "spec/new_spec.rb").ordered
    expect(runner).to have_received(:rspec).with(".", "spec/extra_spec.rb").ordered
  end

  it "checks the same example at the original path on the base" do
    allow(runner).to receive(:rspec).with(".", "spec/new_spec.rb").and_return([failure])
    allow(runner).to receive(:rspec).with(Dir.pwd, "spec/lane_check_spec.rb[1:2]")
      .and_return([failure("spec/lane_check_spec.rb")])
    expect(gate.pass?).to be(true)
  end

  it "fails for a new failure in a moved file" do
    allow(runner).to receive(:rspec).with(".", "spec/new_spec.rb").and_return([failure])
    expect(gate.pass?).to be(false)
  end

  it "fails for a failure in a new file" do
    allow(runner).to receive(:rspec).with(".", "spec/extra_spec.rb").and_return([failure("spec/extra_spec.rb")])
    expect(gate.pass?).to be(false)
  end

  context "when a moved file has an existing offence" do
    let(:issue) { { "cop_name" => "Layout/IndentationWidth" } }
    let(:current) { [issue] }

    before do
      allow(runner).to receive(:rubocop).with(Dir.pwd, ["spec/lane_check_spec.rb"])
        .and_return("spec/lane_check_spec.rb" => [issue])
      allow(runner).to receive(:rubocop).with(".", paths.keys)
        .and_return("spec/new_spec.rb" => current)
    end

    it "accepts the same offence on the moved file" do
      expect(gate.pass?).to be(true)
    end

    it "fails for an extra offence of the same cop" do
      current << issue
      expect(gate.pass?).to be(false)
    end

    it "fails for a different cop even with the same total" do
      current.replace([{ "cop_name" => "Style/StringLiterals" }])
      expect(gate.pass?).to be(false)
    end
  end
end
