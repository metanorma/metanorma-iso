# frozen_string_literal: true

require_relative "../../bin/lane_check/changes"

RSpec.describe LaneCheck::Changes do
  subject(:changes) { described_class.new("base").paths }

  let(:ordinary) { %w[R093 old.rb moved.rb M old/base.rb A new/base.rb] }
  let(:copies) { %w[M100 old/base.rb C099 old/base.rb new/base.rb] }
  let(:source) { ["require_relative '../base'\n"] }

  def git_output(args, fields)
    status = instance_double(Process::Status, success?: true)
    allow(Open3).to receive(:capture2).with("git", *args)
      .and_return([fields.join("\0"), status])
  end

  before do
    git_output(%w[diff -M --name-status -z base --], ordinary)
    git_output(%w[diff -B -M10% -C10% --name-status -z base --], copies)
    git_output(%w[ls-files --others --exclude-standard -z], ["added.rb"])
    allow(File).to receive_messages(file?: true, exist?: true)
    allow(File).to receive(:readlines).with("old/base.rb").and_return(source)
  end

  it "pairs the old implementation once and checks the loader as new" do
    expect(changes).to eq("moved.rb" => "old.rb", "old/base.rb" => nil,
                          "new/base.rb" => "old/base.rb", "added.rb" => nil)
  end

  context "when the original implementation still exists" do
    let(:source) { ["class Base\n", "end\n"] }

    it "gives no credit for an ordinary copy" do
      expect(changes).to include("old/base.rb" => "old/base.rb", "new/base.rb" => nil)
    end
  end
end
