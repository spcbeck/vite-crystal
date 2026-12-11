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
    # Asset resolution mode (`Vite::Mode::Auto`, `Vite::Mode::Development`, or `Vite::Mode::Production`). Defaults to `Vite::Mode::Auto`.
    property mode : Mode

    # Fallback Vite dev server URL used when no `hot_file` exists. Defaults to `"http://localhost:5173"`.
    property dev_server_url : String

    # Public web root directory used to resolve default `hot_file` and manifest paths. Defaults to `"public"`.
    property public_dir : String

    # Output subdirectory inside `public_dir` and URL prefix in production. Defaults to `"build"`.
    property build_dir : String

    # Explicit filesystem path to `.vite/manifest.json` (defaults to `<public_dir>/<build_dir>/.vite/manifest.json`).
    property manifest_path : String?

    # Explicit filesystem path to Vite's `hot` file (defaults to `<public_dir>/hot`).
    property hot_file : String?

    # Optional CDN origin prepended to production URLs (e.g., `"https://cdn.example.com"`). Defaults to `nil`.
    property asset_host : String?

    # Optional Vite `base` subpath prefix applied to both dev and production URLs. Defaults to `""`.
    property base_path : String

    # Automatically prepends the React Fast Refresh preamble before `@vite/client` in dev `tags` calls. Defaults to `false`.
    property? react : Bool

    # Emits `<link rel="modulepreload">` tags for statically imported chunks in production. Defaults to `true`.
    property? preload : Bool

    # Emits Subresource Integrity (`integrity="..."`) attributes in production when present in the manifest. Defaults to `true`.
    property? integrity : Bool

    # Default `crossorigin` attribute on emitted script, stylesheet, and preload tags (`true`, `"anonymous"`, `"use-credentials"`, or `nil`). Defaults to `nil`.
    property crossorigin : (String | Bool)?

    # Default HTML attributes merged onto emitted `<script type="module">` tags. Defaults to `nil`.
    property script_attributes : Hash(String, String)?

    # Default HTML attributes merged onto emitted `<link rel="stylesheet">` tags. Defaults to `nil`.
    property style_attributes : Hash(String, String)?

    # Default HTML attributes merged onto emitted `<link rel="modulepreload">` tags. Defaults to `nil`.
    property preload_attributes : Hash(String, String)?

    # Initializes a `Vite::Config` with optional overrides.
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

    # Creates a new `Vite::Config` and yields it to the block.
    def self.new(& : self ->) : self
      config = new
      yield config
      config
    end

    # :nodoc:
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

    # :nodoc:
    def resolved_out_dir : String
      build = normalized_build_dir
      build.empty? ? @public_dir : File.join(@public_dir, build)
    end

    # :nodoc:
    def resolved_hot_file : String
      @hot_file || File.join(@public_dir, "hot")
    end

    # :nodoc:
    def normalized_build_dir : String
      @build_dir.strip.strip('/')
    end

    # :nodoc:
    def normalized_base_path : String
      @base_path.strip.strip('/')
    end

    # :nodoc:
    def normalized_dev_server_url : String
      @dev_server_url.strip.rstrip('/')
    end

    # :nodoc:
    def normalized_asset_host : String?
      @asset_host.try do |host|
        stripped = host.strip.rstrip('/')
        stripped.empty? ? nil : stripped
      end
    end
  end
end
