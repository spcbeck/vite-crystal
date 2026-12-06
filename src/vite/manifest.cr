require "json"

module Vite
  # Parsed, immutable representation of Vite's `.vite/manifest.json`.
  #
  # ## Example
  #
  # ```
  # manifest = Vite::Manifest.from_file("public/build/.vite/manifest.json")
  # manifest.css_files("src/main.tsx")
  # manifest.preload_files("src/main.tsx")
  # ```
  class Manifest
    getter chunks : Hash(String, Chunk)

    # Creates a manifest from pre-parsed chunks and validates static `imports` references.
    def initialize(@chunks : Hash(String, Chunk), source : String = "<memory>")
      @chunks.each do |key, chunk|
        chunk.imports.each do |ref|
          unless @chunks.has_key?(ref)
            raise ManifestParseError.new("#{key.inspect} references missing import #{ref.inspect}", source)
          end
        end
      end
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
      new(chunks, source)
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

    # Returns all statically imported chunks reachable from `entry` in post-order DFS,
    # safely handling circular import graphs and excluding `entry` itself.
    def imported_chunks(entry : String) : Array(Chunk)
      root = self[entry]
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
      files = [] of String
      seen = Set(String).new

      entries.each do |entry|
        chunk = self[entry]
        append_unique(files, seen, chunk.css)
        imported_chunks(entry).each do |imported|
          append_unique(files, seen, imported.css)
        end
        if chunk.css_file? && seen.add?(chunk.file)
          files << chunk.file
        end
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
      entry_files = Set(String).new
      entries.each do |entry|
        entry_files << self[entry].file
      end

      files = [] of String
      seen = Set(String).new

      entries.each do |entry|
        imported_chunks(entry).each do |imported|
          next if imported.css_file?
          next if entry_files.includes?(imported.file)
          files << imported.file if seen.add?(imported.file)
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
      files = [] of String
      seen = Set(String).new

      entries.each do |entry|
        chunk = self[entry]
        append_unique(files, seen, chunk.assets)
        imported_chunks(entry).each do |imported|
          append_unique(files, seen, imported.assets)
        end
      end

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
