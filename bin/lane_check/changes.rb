# frozen_string_literal: true

require "open3"

module LaneCheck
  # A destination maps to its old name, or nil for a new file.
  class Changes
    def initialize(ref)
      @ref = ref
    end

    def paths
      changes = diff("-M")
      files = changes.to_h { |status, src, dest| [dest, status == "A" ? nil : src] }
      files.select! { |path, _| File.file?(path) }
      recover_moves(files) if files.value?(nil)
      git("ls-files", "--others", "--exclude-standard", "-z").each do |path|
        files[path] = nil if File.file?(path)
      end
      files
    end

    private

    def git(*args)
      output, status = Open3.capture2("git", *args)
      raise "git #{args.first} failed" unless status.success?

      output.split("\0")
    end

    def diff(*flags)
      fields = git("diff", *flags, "--name-status", "-z", @ref, "--")
      rows = []
      until fields.empty?
        status, src = fields.shift(2)
        dest = status.start_with?("R", "C") ? fields.shift : src
        rows << [status, src, dest]
      end
      rows
    end

    # A require shim looks like a rewrite, and autoload lists often change
    # almost every line. Only pair same-name moves with an unused source.
    def recover_moves(files)
      diff("-B", "-M10%", "-C10%").each do |status, src, dest|
        next unless status.start_with?("R", "C") && files.key?(dest) && !files[dest]
        next unless File.basename(src) == File.basename(dest)

        owner = files.key(src)
        next if owner && owner != src
        next if File.exist?(src) && !shim?(src)

        files[src] = nil if files.key?(src)
        files[dest] = src
      end
    end

    def shim?(path)
      lines = File.readlines(path)
      lines.one? && lines.first.start_with?("require ", "require_relative ")
    end
  end

  # Match the lane's gem mapping, including specs without a direct mirror.
  class AffectedSpecs
    def initialize
      @specs = Dir.glob("spec/**/*_spec.rb")
    end

    def for(paths)
      changed = paths.grep(%r{\Aspec/.*_spec\.rb\z})
      mirrors = paths.grep(%r{\Alib/.*\.rb\z}).flat_map { |path| matches(path) }
      changed | mirrors
    end

    private

    def matches(path)
      direct = path.sub(%r{\Alib/}, "spec/").sub(/\.rb\z/, "_spec.rb")
      return [direct] if File.file?(direct)

      name = File.basename(direct)
      named = @specs.select { |spec| File.basename(spec) == name }
      return named unless named.empty?

      by_name_or_constant(File.basename(path, ".rb").split("_")).first(15)
    end

    def by_name_or_constant(words)
      words.size.downto(2) do |size|
        stem = words.first(size).join("_")
        hits = @specs.select { |spec| File.basename(spec).include?(stem) }
        return hits unless hits.empty?
      end
      constant = words.map(&:capitalize).join
      @sources ||= @specs.to_h { |path| [path, File.read(path)] }
      @sources.select { |_, source| source.include?(constant) }.keys
    end
  end
end
