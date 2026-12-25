# frozen_string_literal: true

require "benchmark"
require "rbconfig"
require "tmpdir"

module DocxTiming
  PHASES = {
    parse_xml: :parse, create_document: :template, save_document: :save
  }.freeze

  module Stages
    attr_reader :times

    PHASES.each do |method, phase|
      define_method(method) do |*args|
        start = Process.clock_gettime(Process::CLOCK_MONOTONIC)
        super(*args)
      ensure
        (@times ||= {})[phase] =
          Process.clock_gettime(Process::CLOCK_MONOTONIC) - start
      end
    end
    private(*PHASES.keys)
  end

  module WithoutPruning
    def prune(_document); end
  end

  def self.run(source, mode)
    require "nokogiri"
    require "metanorma/iso/docx"

    adapter = Metanorma::Iso::Docx::Adapter.new
    adapter.extend(Stages)
    if mode == "unpruned"
      Metanorma::Iso::Docx::PreParsePruner.singleton_class.prepend(WithoutPruning)
    end
    elapsed = Dir.mktmpdir("docx-timing-") do |dir|
      Benchmark.realtime { adapter.convert(source, File.join(dir, "output.docx")) }
    end
    parse, template, save = adapter.times.values_at(:parse, :template, :save)
    # Rendering includes builder setup and document properties.
    render = elapsed - parse - template - save
    puts format("%<mode>s  parse %<parse>.3fs  template %<template>.3fs  " \
                "render %<render>.3fs  save %<save>.3fs  total %<total>.3fs",
                mode: mode, parse: parse, template: template, render: render,
                save: save, total: elapsed)
  end
end

if $PROGRAM_NAME == __FILE__
  DocxTiming.run(*ARGV)
else
  # Run each conversion in a fresh process so template and model caches
  # start cold both times and memory from the first run is released.
  desc "Compare DOCX timing with and without pre-parse pruning"
  task "docx:timing", [:path] do |_task, args|
    source = args[:path]
    abort "Usage: rake 'docx:timing[path/to/input.presentation.xml]'" unless source && File.file?(source)

    lib_dir = File.expand_path("..", __dir__)
    %w[unpruned pruned].each do |mode|
      system(RbConfig.ruby, "-I", lib_dir, __FILE__, File.expand_path(source), mode) ||
        abort("DOCX timing failed in #{mode} mode")
    end
  end
end
