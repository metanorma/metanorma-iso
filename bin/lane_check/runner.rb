# frozen_string_literal: true

require "fileutils"
require "json"
require "timeout"
require "tmpdir"

module LaneCheck
  class Runner
    def initialize
      @logs = File.expand_path("tmp/check")
      FileUtils.mkdir_p(@logs)
    end

    def with_base(ref)
      Dir.mktmpdir("lane-", @logs) do |dir|
        tree = File.join(dir, "base")
        git("add", "--quiet", "--detach", tree, ref)
        begin
          lock = "Gemfile.lock"
          FileUtils.cp(lock, tree) if File.file?(lock) && !File.exist?(File.join(tree, lock))
          yield tree
        ensure
          git("remove", "--force", tree)
        end
      end
    end

    def rspec(dir, target)
      label = dir == "." ? "current" : "base"
      log = File.join("rspec", label, target.partition("[").first)
      file = File.join(@logs, "#{log}.json")
      FileUtils.mkdir_p(File.dirname(file))
      FileUtils.rm_f(file)
      args = ["rspec", target, "--format", "progress", "--format", "json", "--out", file]
      status = execute(dir, args, "#{log}.log")
      raise "No RSpec report. See tmp/check/#{log}.log" unless File.size?(file)

      data = JSON.parse(File.read(file))
      failures = data.fetch("examples").select { |example| example.fetch("status") == "failed" }
      unless valid_run?(data.fetch("summary"), failures, status)
        raise "RSpec failed outside the expected examples. See tmp/check/#{log}.log"
      end

      puts "#{label} #{target} — #{data.fetch('summary_line')}"
      failures
    end

    def rubocop(dir, paths)
      return {} if paths.empty?

      args = ["rubocop", "--force-exclusion", "--format", "json", *paths]
      log = dir == "." ? "rubocop.log" : "rubocop-base.log"
      status = execute(dir, args, log)
      raise "RuboCop crashed. See tmp/check/#{log}" unless [0, 1].include?(status.exitstatus)

      data = JSON.parse(File.read(File.join(@logs, log)))
      files = data.fetch("files").to_h { |entry| [entry.fetch("path"), entry.fetch("offenses")] }
      if !status.success? && files.values.all?(&:empty?)
        raise "RuboCop failed without reporting offences. See tmp/check/#{log}"
      end

      files
    end

    private

    def valid_run?(summary, failures, status)
      summary.fetch("errors_outside_of_examples_count").zero? &&
        summary.fetch("failure_count") == failures.size &&
        status.exitstatus == (failures.empty? ? 0 : 1)
    end

    def git(*)
      system("git", "worktree", *, exception: true)
    end

    # Wait for this process (including on timeout) before starting another.
    def execute(dir, args, log)
      output = File.join(@logs, log)
      limit = Integer(ENV.fetch("CHECK_SPEC_LIMIT", "3600"))
      raise "CHECK_SPEC_LIMIT must be positive" unless limit.positive?

      pid = Process.spawn("bundle", "exec", *args, chdir: dir, pgroup: true,
                                                   out: output, err: args.first == "rspec" ? [:child, :out] : :err)
      Timeout.timeout(limit) { Process.wait2(pid).last }
    rescue Timeout::Error
      Process.kill("KILL", -pid)
      Process.wait(pid)
      raise "Timed out running #{args.first} on #{args[1]}"
    end
  end
end
