require "json"

module Vite
  # Represents a single entry in Vite's `.vite/manifest.json`.
  struct Chunk
    include JSON::Serializable

    getter file : String
    getter src : String?
    getter name : String?
    getter integrity : String?
    getter css : Array(String) = [] of String
    getter assets : Array(String) = [] of String
    getter imports : Array(String) = [] of String

    @[JSON::Field(key: "dynamicImports")]
    getter dynamic_imports : Array(String) = [] of String

    @[JSON::Field(key: "isEntry")]
    getter? entry : Bool = false

    @[JSON::Field(key: "isDynamicEntry")]
    getter? dynamic_entry : Bool = false

    @[JSON::Field(key: "isWorker")]
    getter? worker : Bool = false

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
