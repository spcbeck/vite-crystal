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
      file.split('?', 2).first.downcase.ends_with?(".css")
    end
  end
end
