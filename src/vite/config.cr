module Vite
  # Controls how `Vite::Client` determines whether to serve assets from the
  # Vite dev server or from a compiled production manifest.
  enum Mode
    # Checks for the `hot` file on disk; uses dev mode if present, production otherwise.
    Auto
    # Always uses the Vite dev server.
    Development
    # Always uses the production manifest and skips `hot` file checks.
    Production
  end

  # Configuration for `Vite::Client`.
  #
  # ## Example
  #
  # ```
  # config = Vite::Config.new do |cfg|
  #   cfg.mode = Vite::Mode::Production
  #   cfg.build_dir = "build"
  #   cfg.asset_host = "https://cdn.example.com"
  # end
  # ```
  class Config
    property mode : Mode
    property dev_server_url : String
    property public_dir : String
    property build_dir : String
    property manifest_path : String?
    property hot_file : String?
    property asset_host : String?
    property base_path : String
    property? react : Bool
    property? preload : Bool
    property? integrity : Bool
    property crossorigin : (String | Bool)?
    property script_attributes : Hash(String, String)?
    property style_attributes : Hash(String, String)?
    property preload_attributes : Hash(String, String)?

    def initialize(
      @mode : Mode = Mode::Auto,
      @dev_server_url : String = "http://localhost:5173",
      @public_dir : String = "public",
      @build_dir : String = "build",
      @manifest_path : String? = nil,
      @hot_file : String? = nil,
      @asset_host : String? = nil,
      @base_path : String = "",
      @react : Bool = false,
      @preload : Bool = true,
      @integrity : Bool = true,
      @crossorigin : (String | Bool)? = nil,
      @script_attributes : Hash(String, String)? = nil,
      @style_attributes : Hash(String, String)? = nil,
      @preload_attributes : Hash(String, String)? = nil,
    )
    end

    def self.new(& : self ->) : self
      config = new
      yield config
      config
    end

    # Returns the manifest file path on disk, respecting an explicit `manifest_path`
    # or defaulting to `<public_dir>/<build_dir>/.vite/manifest.json`.
    def resolved_manifest_path : String
      if explicit = @manifest_path
        return explicit
      end

      build = normalized_build_dir
      if build.empty?
        File.join(@public_dir, ".vite", "manifest.json")
      else
        File.join(@public_dir, build, ".vite", "manifest.json")
      end
    end

    # Returns the output directory on disk (`<public_dir>/<build_dir>` or `<public_dir>`).
    def resolved_out_dir : String
      build = normalized_build_dir
      build.empty? ? @public_dir : File.join(@public_dir, build)
    end

    # Returns the `hot` file path on disk, defaulting to `<public_dir>/hot`.
    def resolved_hot_file : String
      @hot_file || File.join(@public_dir, "hot")
    end

    # Returns `build_dir` stripped of surrounding whitespace and slashes.
    def normalized_build_dir : String
      @build_dir.strip.strip('/')
    end

    # Returns `base_path` stripped of surrounding whitespace and slashes.
    def normalized_base_path : String
      @base_path.strip.strip('/')
    end

    # Returns `dev_server_url` stripped of surrounding whitespace and trailing slashes.
    def normalized_dev_server_url : String
      @dev_server_url.strip.rstrip('/')
    end

    # Returns `asset_host` normalized without trailing slashes, or `nil` if unset/blank.
    def normalized_asset_host : String?
      @asset_host.try do |host|
        stripped = host.strip.rstrip('/')
        stripped.empty? ? nil : stripped
      end
    end
  end
end
