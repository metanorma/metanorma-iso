# frozen_string_literal: true

require "optparse"
require_relative "lane_check/changes"
require_relative "lane_check/runner"

module LaneCheck
  class Gate
    RUBY_FILE = %r{(?:\.(?:rb|rake|gemspec)|(?:^|/)Rakefile)\z}

    def initialize(base, runner: Runner.new, output: $stdout)
      @base = base
      @runner = runner
      @output = output
      @paths = Changes.new(base).paths
    end

    def pass?
      specs = AffectedSpecs.new.for(@paths.keys)
      if specs.empty? && @paths.keys.grep(%r{\A(?:lib/|Gemfile(?:\.lock)?\z)|\.gemspec\z}).any?
        raise "No specs mapped to the changed library files"
      end

      failures = specs.to_h { |path| [path, @runner.rspec(".", path)] }
        .reject { |_, failed| failed.empty? }
      offences = @runner.rubocop(".", @paths.keys.grep(RUBY_FILE))
      @runner.with_base(@base) do |tree|
        compare_specs(failures, tree, @paths) unless ENV["CHECK_NO_BASE_RERUN"]
        compare_lint(offences, tree)
      end
      compare_merge(failures)
      report_specs(specs, failures)
      failures.empty? && offences.values.all?(&:empty?)
    end

    private

    def compare_merge(failures)
      ENV["CHECK_COMPARE"].to_s.split.each do |ref|
        break if failures.empty?
        next if ref == @base

        @runner.with_base(ref) { |tree| compare_specs(failures, tree, Changes.new(ref).paths) }
      end
    end

    def compare_specs(failures, tree, paths)
      failures.delete_if do |path, examples|
        original = paths.fetch(path, path)
        next false unless original && File.file?(File.join(tree, original))

        ids = examples.map { |example| scoped_id(example) }
        baseline = @runner.rspec(tree, "#{original}[#{ids.join(',')}]")
        existing = baseline.map { |example| signature(example) }
        examples.reject! { |example| existing.include?(signature(example)) }
        examples.empty?
      end
    end

    def scoped_id(example)
      example.fetch("id").match(/\[([\d:]+)\]\z/)[1]
    end

    # The path and the enclosing described class can both change in a move.
    def signature(example)
      [scoped_id(example), example.fetch("description"), example.dig("exception", "class")]
    end

    def compare_lint(offences, tree)
      originals = @paths.values_at(*offences.keys).compact.grep(RUBY_FILE)
      previous = @runner.rubocop(tree, originals)
      total = offences.values.sum(&:size)
      offences.each do |path, issues|
        counts = previous.fetch(@paths[path], []).map { |issue| issue.fetch("cop_name") }.tally
        issues.reject! do |issue|
          cop = issue.fetch("cop_name")
          next false unless counts.fetch(cop, 0).positive?

          counts[cop] -= 1
          true
        end
      end
      report_lint(offences, previous.values.sum(&:size), total)
    end

    def report_lint(offences, before, total)
      added = offences.values.sum(&:size)
      @output.puts "rubocop: #{added.zero? ? 'PASS' : 'FAIL'} #{before} -> #{total} offences, #{added} new"
      offences.each do |path, issues|
        issues.each do |issue|
          @output.puts "  #{path}:#{issue.dig('location', 'line')} #{issue['cop_name']} #{issue['message']}"
        end
      end
    end

    def report_specs(specs, failures)
      @output.puts "specs: #{failures.empty? ? 'PASS' : 'FAIL'} #{specs.size} files, " \
                   "#{failures.values.sum(&:size)} new failures"
      failures.each do |path, examples|
        examples.each do |example|
          @output.puts "  #{path}:#{example['line_number']} #{example['full_description']}"
          @output.puts example.dig("exception", "message")
        end
      end
    end
  end

  def self.pass?(args)
    base = ENV.fetch("CHECK_BASE", "origin/main")
    verbose = nil
    OptionParser.new do |opts|
      opts.on("--base REF") { |ref| base = ref }
      opts.on("--verbose LOCATION") { |location| verbose = location }
      opts.on("--all-failures") {} # All failures are always reported.
    end.parse!(args)
    raise OptionParser::InvalidArgument, args.join(" ") unless args.empty?

    if verbose
      raise "Expected one spec file" unless verbose.match?(/\A(?:\.\/)?spec\/.+_spec\.rb(?::\d+)*\z/)

      exec("bundle", "exec", "rspec", verbose, "--format", "documentation")
    end
    ref, status = Open3.capture2("git", "merge-base", "HEAD", base)
    raise "Cannot resolve base #{base}" unless status.success?

    Gate.new(ref.strip).pass?
  end
end

if $PROGRAM_NAME == __FILE__
  $stdout.sync = true
  exit(LaneCheck.pass?(ARGV) ? 0 : 1)
end
