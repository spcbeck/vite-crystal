require "json"

module Vite
  # Represents a single entry in Vite's `.vite/manifest.json`.
  struct Chunk
    include JSON::Serializable

    # Compiled output file path relative to Vite's build directory.
    getter file : String

    # Original source file path, if emitted by Vite.
    getter src : String?

    # Rollup chunk name, if present.
    getter name : String?

    # Subresource Integrity hash (e.g., `"sha384-..."`), if emitted in the manifest.
    getter integrity : String?

    # Direct CSS files imported by this chunk.
    getter css : Array(String) = [] of String

    # Non-CSS static assets imported by this chunk.
    getter assets : Array(String) = [] of String

    # Manifest keys of statically imported chunks.
    getter imports : Array(String) = [] of String

    # Manifest keys of dynamically imported chunks.
    @[JSON::Field(key: "dynamicImports")]
    getter dynamic_imports : Array(String) = [] of String

    # Returns `true` if this chunk is an application entrypoint.
    @[JSON::Field(key: "isEntry")]
    getter? entry : Bool = false

    # Returns `true` if this chunk is a dynamic import entrypoint.
    @[JSON::Field(key: "isDynamicEntry")]
    getter? dynamic_entry : Bool = false

    # Returns `true` if this chunk is a Web Worker bundle.
    @[JSON::Field(key: "isWorker")]
    getter? worker : Bool = false

    # Returns `true` if this chunk is a Web Worker entrypoint.
    @[JSON::Field(key: "isWorkerEntry")]
    getter? worker_entry : Bool = false

    # Returns `true` if the emitted `file` for this chunk is a CSS stylesheet.
    def css_file? : Bool
      slice = file.to_slice
      len = slice.size
      idx = 0
      while idx < len
        byte = slice.unsafe_fetch(idx)
        break if byte == '?'.ord || byte == '#'.ord
        idx += 1
      end
      return false if idx < 4

      slice.unsafe_fetch(idx - 4) == '.'.ord &&
        (slice.unsafe_fetch(idx - 3) | 0x20_u8) == 'c'.ord &&
        (slice.unsafe_fetch(idx - 2) | 0x20_u8) == 's'.ord &&
        (slice.unsafe_fetch(idx - 1) | 0x20_u8) == 's'.ord
    end
  end
end
