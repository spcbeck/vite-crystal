require "digest/sha256"
require "json"

module Vite
  # Parsed, immutable representation of Vite's `.vite/manifest.json`.
  #
  # Static `imports` references and per-entrypoint dependency graphs are
  # validated and precomputed at initialization time so runtime lookups are O(1).
  #
  # ## Example
  #
  # ```
  # manifest = Vite::Manifest.from_file("public/build/.vite/manifest.json")
  # manifest.css_files("src/main.tsx")
  # manifest.preload_files("src/main.tsx")
  # ```
  class Manifest
    # :nodoc:
    record ResolvedEntry,
      chunk : Chunk,
      css : Array(String),
      preloads : Array(String),
      assets : Array(String)

    # :nodoc:
    EMPTY_STRINGS = [] of String

    # Parsed manifest chunks keyed by Vite entry/source key.
    getter chunks : Hash(String, Chunk)

    # SHA-256 hex digest of the manifest content.
    getter hash : String
    @resolved_entries : Hash(String, ResolvedEntry)
    @integrity_by_file : Hash(String, String)

    # Creates a manifest from pre-parsed chunks, validates static `imports`
    # references, and precomputes resolved dependency lists for all entrypoints.
    def initialize(@chunks : Hash(String, Chunk), source : String = "<memory>", hash : String? = nil)
      @chunks.each do |key, chunk|
        chunk.imports.each do |ref|
          unless @chunks.has_key?(ref)
            raise ManifestParseError.new("#{key.inspect} references missing import #{ref.inspect}", source)
          end
        end
      end

      @resolved_entries = Hash(String, ResolvedEntry).new
      @integrity_by_file = Hash(String, String).new

      @chunks.each do |key, chunk|
        @resolved_entries[key] = build_resolved_entry(key, chunk) if chunk.entry?
        if integrity = chunk.integrity
          @integrity_by_file[chunk.file] = integrity unless integrity.empty?
        end
      end

      @hash = hash || compute_chunks_hash(@chunks)
    end

    # Reads and parses a manifest file from disk.
    #
    # Raises `ManifestNotFoundError` if `path` does not exist.
    # Raises `ManifestParseError` if the JSON is invalid or references missing static imports.
    def self.from_file(path : String) : Manifest
      content = File.read(path)
      from_json(content, path)
    rescue File::NotFoundError
      raise ManifestNotFoundError.new(path)
    end

    # Parses a manifest from a JSON string.
    #
    # Raises `ManifestParseError` if the JSON is malformed or has dangling static `imports`.
    def self.from_json(json : String, source : String = "<string>") : Manifest
      chunks = Hash(String, Chunk).from_json(json)
      new(chunks, source, hash: Digest::SHA256.hexdigest(json))
    rescue ex : JSON::SerializableError | JSON::ParseException
      raise ManifestParseError.new(ex.message || "malformed JSON", source)
    end

    # Looks up a chunk by source key.
    #
    # Raises `EntryNotFoundError` if `key` is absent from the manifest.
    def [](key : String) : Chunk
      @chunks[key]? || raise EntryNotFoundError.new(key, @chunks.keys.sort!)
    end

    # Looks up a chunk by source key, returning `nil` if missing.
    #
    # ## Example
    #
    # ```
    # if chunk = manifest["src/optional.ts"]?
    #   puts chunk.file
    # end
    # ```
    def []?(key : String) : Chunk?
      @chunks[key]?
    end

    # Returns `true` if `key` exists in the manifest.
    def has_key?(key : String) : Bool
      @chunks.has_key?(key)
    end

    # Returns the SRI `integrity` hash for an emitted output `file`, if present in the manifest.
    def integrity_for_file(file : String) : String?
      return if @integrity_by_file.empty?
      @integrity_by_file[file]?
    end

    # :nodoc:
    def resolved_entry(key : String) : ResolvedEntry
      @resolved_entries[key]? || build_resolved_entry(key, self[key])
    end

    # Returns all statically imported chunks reachable from `entry` in post-order DFS,
    # safely handling circular import graphs and excluding `entry` itself.
    def imported_chunks(entry : String) : Array(Chunk)
      root = self[entry]
      return [] of Chunk if root.imports.empty?

      chunks = [] of Chunk
      seen = Set(String){entry}
      collect_imported_chunks(root, chunks, seen)
      chunks
    end

    # Returns deduplicated CSS output file paths for `entries` and their transitive static imports.
    def css_files(*entries : String) : Array(String)
      css_files(entries)
    end

    # :ditto:
    def css_files(entries : Enumerable(String)) : Array(String)
      if single = single_entry(entries)
        return resolved_entry(single).css.dup
      end

      files = [] of String
      seen = Set(String).new

      entries.each do |entry|
        append_unique(files, seen, resolved_entry(entry).css)
      end

      files
    end

    # Returns deduplicated JS chunk paths to `<link rel="modulepreload">` for `entries`,
    # excluding CSS files and files already emitted directly as entrypoints.
    def preload_files(*entries : String) : Array(String)
      preload_files(entries)
    end

    # :ditto:
    def preload_files(entries : Enumerable(String)) : Array(String)
      if single = single_entry(entries)
        return resolved_entry(single).preloads.dup
      end

      entry_files = Set(String).new
      resolved = [] of ResolvedEntry
      entries.each do |entry|
        item = resolved_entry(entry)
        entry_files << item.chunk.file
        resolved << item
      end

      files = [] of String
      seen = Set(String).new

      resolved.each do |item|
        item.preloads.each do |file|
          next if entry_files.includes?(file)
          files << file if seen.add?(file)
        end
      end

      files
    end

    # Returns deduplicated non-CSS asset paths referenced by `entries` and their transitive static imports.
    def asset_files(*entries : String) : Array(String)
      asset_files(entries)
    end

    # :ditto:
    def asset_files(entries : Enumerable(String)) : Array(String)
      if single = single_entry(entries)
        return resolved_entry(single).assets.dup
      end

      files = [] of String
      seen = Set(String).new

      entries.each do |entry|
        append_unique(files, seen, resolved_entry(entry).assets)
      end

      files
    end

    private def compute_chunks_hash(chunks : Hash(String, Chunk)) : String
      Digest::SHA256.hexdigest do |ctx|
        chunks.keys.sort!.each do |key|
          chunk = chunks[key]
          ctx.update(key)
          ctx.update("\0")
          ctx.update(chunk.file)
          if integrity = chunk.integrity
            ctx.update("\0")
            ctx.update(integrity)
          end
          ctx.update("\n")
        end
      end
    end

    private def build_resolved_entry(key : String, chunk : Chunk) : ResolvedEntry
      return build_leaf_resolved_entry(chunk) if chunk.imports.empty?

      imported = imported_chunks(key)
      css = collect_entry_css(chunk, imported)
      preloads = collect_entry_preloads(chunk, imported)
      assets = collect_entry_assets(chunk, imported)

      ResolvedEntry.new(chunk, css, preloads, assets)
    end

    private def build_leaf_resolved_entry(chunk : Chunk) : ResolvedEntry
      css = if chunk.css.empty?
              chunk.css_file? ? [chunk.file] : EMPTY_STRINGS
            else
              collect_leaf_css(chunk)
            end

      assets = chunk.assets.empty? ? EMPTY_STRINGS : dedupe_array(chunk.assets)
      ResolvedEntry.new(chunk, css, EMPTY_STRINGS, assets)
    end

    private def collect_leaf_css(chunk : Chunk) : Array(String)
      files = dedupe_array(chunk.css)
      if chunk.css_file? && !files.includes?(chunk.file)
        files << chunk.file
      end
      files
    end

    private def collect_entry_css(chunk : Chunk, imported : Array(Chunk)) : Array(String)
      files = [] of String
      seen = Set(String).new
      append_unique(files, seen, chunk.css)
      imported.each { |item| append_unique(files, seen, item.css) }
      if chunk.css_file? && seen.add?(chunk.file)
        files << chunk.file
      end
      files.empty? ? EMPTY_STRINGS : files
    end

    private def collect_entry_preloads(chunk : Chunk, imported : Array(Chunk)) : Array(String)
      files = [] of String
      seen = Set(String).new
      imported.each do |item|
        next if item.css_file? || item.file == chunk.file
        files << item.file if seen.add?(item.file)
      end
      files.empty? ? EMPTY_STRINGS : files
    end

    private def collect_entry_assets(chunk : Chunk, imported : Array(Chunk)) : Array(String)
      files = [] of String
      seen = Set(String).new
      append_unique(files, seen, chunk.assets)
      imported.each { |item| append_unique(files, seen, item.assets) }
      files.empty? ? EMPTY_STRINGS : files
    end

    private def single_entry(entries : Enumerable(String)) : String?
      if entries.is_a?(Indexable(String)) && entries.size == 1
        entries.unsafe_fetch(0)
      end
    end

    private def dedupe_array(items : Array(String)) : Array(String)
      return [items.first] if items.size == 1

      files = Array(String).new(items.size)
      seen = Set(String).new(items.size)
      append_unique(files, seen, items)
      files
    end

    private def collect_imported_chunks(chunk : Chunk, acc : Array(Chunk), seen : Set(String)) : Nil
      chunk.imports.each do |ref|
        next unless seen.add?(ref)
        imported = @chunks[ref]
        collect_imported_chunks(imported, acc, seen)
        acc << imported
      end
    end

    private def append_unique(target : Array(String), seen : Set(String), items : Array(String)) : Nil
      items.each do |item|
        target << item if seen.add?(item)
      end
    end
  end
end
