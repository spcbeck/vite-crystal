require "./vite/version"
require "./vite/error"
require "./vite/config"
require "./vite/chunk"
require "./vite/manifest"
require "./vite/tag_builder"
require "./vite/client"

{% if flag?(:docs) %}
  require "./vite/proxy"
{% end %}

# Framework-agnostic [Vite](https://vite.dev/) backend integration for Crystal.
#
# Use the module-level helpers (`Vite.configure`, `Vite.tags`, `Vite.asset_path`)
# for applications with a single Vite bundle, or instantiate `Vite::Client` directly
# for dependency injection, isolated tests, or multiple bundles.
#
# Opt in to `require "vite/proxy"` to enable `Vite::DevProxy` when proxying the
# Vite dev server and HMR WebSockets through your Crystal backend.
#
# ## Example
#
# ```
# require "vite"
#
# Vite.configure do |cfg|
#   cfg.mode = ENV["APP_ENV"]? == "production" ? Vite::Mode::Production : Vite::Mode::Development
#   cfg.build_dir = "build"
# end
#
# # Emits dev scripts while Vite is running, or manifest CSS + script + modulepreload in production
# Vite.tags("src/main.tsx")
# Vite.asset_path("src/assets/logo.svg")
# ```
module Vite
  @@client = Atomic(Client?).new(nil)
  @@client_lock = Mutex.new

  # Configures the default `Vite::Client` instance safely across threads.
  #
  # Optionally accepts an embedded `manifest` to avoid reading from disk in production.
  def self.configure(manifest : Manifest? = nil, & : Config ->) : Client
    config = Config.new
    yield config
    new_client = Client.new(config, manifest: manifest)
    @@client_lock.synchronize { @@client.set(new_client, :release) }
    new_client
  end

  # Returns the default `Vite::Client`, lazily initializing one with default settings if needed.
  def self.client : Client
    if cached = @@client.get(:acquire)
      return cached
    end

    @@client_lock.synchronize do
      @@client.get(:relaxed) || begin
        created = Client.new
        @@client.set(created, :release)
        created
      end
    end
  end

  # Resets the default `Vite::Client` instance.
  def self.reset! : Nil
    @@client_lock.synchronize { @@client.set(nil, :release) }
  end

  # Returns `true` when the default client is operating in dev mode.
  def self.dev? : Bool
    client.dev?
  end

  # Returns the active dev server URL from the default client.
  def self.dev_server_url : String
    client.dev_server_url
  end

  # Returns the cached manifest from the default client.
  def self.manifest : Manifest
    client.manifest
  end

  # Eagerly loads and caches the manifest on the default client.
  def self.load_manifest! : Manifest
    client.load_manifest!
  end

  # Reloads the manifest on the default client.
  def self.reload! : Nil
    client.reload!
  end

  # Returns the SHA-256 hex digest of the production manifest on the default client,
  # or `nil` in dev mode.
  def self.manifest_hash : String?
    client.manifest_hash
  end

  # :nodoc:
  def self.tags(
    *,
    nonce : String? = nil,
    preload : Bool? = nil,
    react : Bool? = nil,
    crossorigin : (String | Bool)? = nil,
    attributes : Hash(String, String)? = nil,
  ) : String
    ""
  end

  # Emits all tags needed for `entries` using the default client.
  def self.tags(
    *entries : String,
    nonce : String? = nil,
    preload : Bool? = nil,
    react : Bool? = nil,
    crossorigin : (String | Bool)? = nil,
    attributes : Hash(String, String)? = nil,
  ) : String
    client.tags(entries, nonce: nonce, preload: preload, react: react, crossorigin: crossorigin, attributes: attributes)
  end

  # :ditto:
  def self.tags(
    entries : Enumerable(String),
    nonce : String? = nil,
    preload : Bool? = nil,
    react : Bool? = nil,
    crossorigin : (String | Bool)? = nil,
    attributes : Hash(String, String)? = nil,
  ) : String
    client.tags(entries, nonce: nonce, preload: preload, react: react, crossorigin: crossorigin, attributes: attributes)
  end

  # :nodoc:
  def self.tags(
    io : IO,
    *,
    nonce : String? = nil,
    preload : Bool? = nil,
    react : Bool? = nil,
    crossorigin : (String | Bool)? = nil,
    attributes : Hash(String, String)? = nil,
  ) : Nil
  end

  # Streams all tags needed for `entries` directly to `io` using the default client.
  def self.tags(
    io : IO,
    *entries : String,
    nonce : String? = nil,
    preload : Bool? = nil,
    react : Bool? = nil,
    crossorigin : (String | Bool)? = nil,
    attributes : Hash(String, String)? = nil,
  ) : Nil
    client.tags(io, entries, nonce: nonce, preload: preload, react: react, crossorigin: crossorigin, attributes: attributes)
  end

  # :ditto:
  def self.tags(
    io : IO,
    entries : Enumerable(String),
    nonce : String? = nil,
    preload : Bool? = nil,
    react : Bool? = nil,
    crossorigin : (String | Bool)? = nil,
    attributes : Hash(String, String)? = nil,
  ) : Nil
    client.tags(io, entries, nonce: nonce, preload: preload, react: react, crossorigin: crossorigin, attributes: attributes)
  end

  # Emits the `@vite/client` script tag in dev mode using the default client.
  def self.client_tag(
    nonce : String? = nil,
    crossorigin : (String | Bool)? = nil,
    attributes : Hash(String, String)? = nil,
  ) : String
    client.client_tag(nonce: nonce, crossorigin: crossorigin, attributes: attributes)
  end

  # Streams the `@vite/client` script tag to `io` in dev mode using the default client.
  def self.client_tag(
    io : IO,
    nonce : String? = nil,
    crossorigin : (String | Bool)? = nil,
    attributes : Hash(String, String)? = nil,
  ) : Nil
    client.client_tag(io, nonce: nonce, crossorigin: crossorigin, attributes: attributes)
  end

  # Emits the React Refresh preamble `<script>` in dev mode using the default client.
  def self.react_refresh_tag(nonce : String? = nil) : String
    client.react_refresh_tag(nonce: nonce)
  end

  # Streams the React Refresh preamble `<script>` to `io` in dev mode using the default client.
  def self.react_refresh_tag(io : IO, nonce : String? = nil) : Nil
    client.react_refresh_tag(io, nonce: nonce)
  end

  # :nodoc:
  def self.stylesheet_tags(
    *,
    nonce : String? = nil,
    crossorigin : (String | Bool)? = nil,
    attributes : Hash(String, String)? = nil,
  ) : String
    ""
  end

  # Emits `<link rel="stylesheet">` tags for `entries` using the default client.
  def self.stylesheet_tags(
    *entries : String,
    nonce : String? = nil,
    crossorigin : (String | Bool)? = nil,
    attributes : Hash(String, String)? = nil,
  ) : String
    client.stylesheet_tags(entries, nonce: nonce, crossorigin: crossorigin, attributes: attributes)
  end

  # :ditto:
  def self.stylesheet_tags(
    entries : Enumerable(String),
    nonce : String? = nil,
    crossorigin : (String | Bool)? = nil,
    attributes : Hash(String, String)? = nil,
  ) : String
    client.stylesheet_tags(entries, nonce: nonce, crossorigin: crossorigin, attributes: attributes)
  end

  # :nodoc:
  def self.stylesheet_tags(
    io : IO,
    *,
    nonce : String? = nil,
    crossorigin : (String | Bool)? = nil,
    attributes : Hash(String, String)? = nil,
  ) : Nil
  end

  # Streams `<link rel="stylesheet">` tags for `entries` to `io` using the default client.
  def self.stylesheet_tags(
    io : IO,
    *entries : String,
    nonce : String? = nil,
    crossorigin : (String | Bool)? = nil,
    attributes : Hash(String, String)? = nil,
  ) : Nil
    client.stylesheet_tags(io, entries, nonce: nonce, crossorigin: crossorigin, attributes: attributes)
  end

  # :ditto:
  def self.stylesheet_tags(
    io : IO,
    entries : Enumerable(String),
    nonce : String? = nil,
    crossorigin : (String | Bool)? = nil,
    attributes : Hash(String, String)? = nil,
  ) : Nil
    client.stylesheet_tags(io, entries, nonce: nonce, crossorigin: crossorigin, attributes: attributes)
  end

  # :nodoc:
  def self.script_tags(
    *,
    nonce : String? = nil,
    crossorigin : (String | Bool)? = nil,
    attributes : Hash(String, String)? = nil,
  ) : String
    ""
  end

  # Emits `<script type="module">` tags for non-CSS `entries` using the default client.
  def self.script_tags(
    *entries : String,
    nonce : String? = nil,
    crossorigin : (String | Bool)? = nil,
    attributes : Hash(String, String)? = nil,
  ) : String
    client.script_tags(entries, nonce: nonce, crossorigin: crossorigin, attributes: attributes)
  end

  # :ditto:
  def self.script_tags(
    entries : Enumerable(String),
    nonce : String? = nil,
    crossorigin : (String | Bool)? = nil,
    attributes : Hash(String, String)? = nil,
  ) : String
    client.script_tags(entries, nonce: nonce, crossorigin: crossorigin, attributes: attributes)
  end

  # :nodoc:
  def self.script_tags(
    io : IO,
    *,
    nonce : String? = nil,
    crossorigin : (String | Bool)? = nil,
    attributes : Hash(String, String)? = nil,
  ) : Nil
  end

  # Streams `<script type="module">` tags for non-CSS `entries` to `io` using the default client.
  def self.script_tags(
    io : IO,
    *entries : String,
    nonce : String? = nil,
    crossorigin : (String | Bool)? = nil,
    attributes : Hash(String, String)? = nil,
  ) : Nil
    client.script_tags(io, entries, nonce: nonce, crossorigin: crossorigin, attributes: attributes)
  end

  # :ditto:
  def self.script_tags(
    io : IO,
    entries : Enumerable(String),
    nonce : String? = nil,
    crossorigin : (String | Bool)? = nil,
    attributes : Hash(String, String)? = nil,
  ) : Nil
    client.script_tags(io, entries, nonce: nonce, crossorigin: crossorigin, attributes: attributes)
  end

  # :nodoc:
  def self.preload_tags(
    *,
    nonce : String? = nil,
    crossorigin : (String | Bool)? = nil,
    attributes : Hash(String, String)? = nil,
  ) : String
    ""
  end

  # Emits `<link rel="modulepreload">` tags for `entries` using the default client.
  def self.preload_tags(
    *entries : String,
    nonce : String? = nil,
    crossorigin : (String | Bool)? = nil,
    attributes : Hash(String, String)? = nil,
  ) : String
    client.preload_tags(entries, nonce: nonce, crossorigin: crossorigin, attributes: attributes)
  end

  # :ditto:
  def self.preload_tags(
    entries : Enumerable(String),
    nonce : String? = nil,
    crossorigin : (String | Bool)? = nil,
    attributes : Hash(String, String)? = nil,
  ) : String
    client.preload_tags(entries, nonce: nonce, crossorigin: crossorigin, attributes: attributes)
  end

  # :nodoc:
  def self.preload_tags(
    io : IO,
    *,
    nonce : String? = nil,
    crossorigin : (String | Bool)? = nil,
    attributes : Hash(String, String)? = nil,
  ) : Nil
  end

  # Streams `<link rel="modulepreload">` tags for `entries` to `io` using the default client.
  def self.preload_tags(
    io : IO,
    *entries : String,
    nonce : String? = nil,
    crossorigin : (String | Bool)? = nil,
    attributes : Hash(String, String)? = nil,
  ) : Nil
    client.preload_tags(io, entries, nonce: nonce, crossorigin: crossorigin, attributes: attributes)
  end

  # :ditto:
  def self.preload_tags(
    io : IO,
    entries : Enumerable(String),
    nonce : String? = nil,
    crossorigin : (String | Bool)? = nil,
    attributes : Hash(String, String)? = nil,
  ) : Nil
    client.preload_tags(io, entries, nonce: nonce, crossorigin: crossorigin, attributes: attributes)
  end

  # :nodoc:
  def self.preload_header(*, crossorigin : (String | Bool)? = nil) : String?
    nil
  end

  # Formats an RFC 8288 HTTP `Link` preload header value for `entries` using the default client.
  def self.preload_header(*entries : String, crossorigin : (String | Bool)? = nil) : String?
    client.preload_header(entries, crossorigin: crossorigin)
  end

  # :ditto:
  def self.preload_header(entries : Enumerable(String), crossorigin : (String | Bool)? = nil) : String?
    client.preload_header(entries, crossorigin: crossorigin)
  end

  # Resolves the URL path for a single entrypoint or static asset using the default client.
  #
  # Raises `EntryNotFoundError` in production if `entry` is absent from the manifest.
  def self.asset_path(entry : String) : String
    client.asset_path(entry)
  end

  # Resolves the URL path for a single entrypoint or static asset using the default client,
  # returning `nil` in production if `entry` is absent from the manifest.
  def self.asset_path?(entry : String) : String?
    client.asset_path?(entry)
  end

  # Reads the compiled output file for `entry` from disk using the default client.
  #
  # Raises `EntryNotFoundError` if `entry` is absent from the manifest.
  # Raises `Vite::Error` if the file escapes the build directory or is missing on disk.
  def self.content(entry : String) : String
    client.content(entry)
  end

  # Reads the compiled output file for `entry` from disk using the default client,
  # returning `nil` if `entry` is absent or missing on disk.
  def self.content?(entry : String) : String?
    client.content?(entry)
  end

  # :nodoc:
  def self.css_paths : Array(String)
    [] of String
  end

  # Resolves stylesheet URLs for `entries` using the default client.
  def self.css_paths(*entries : String) : Array(String)
    client.css_paths(entries)
  end

  # :ditto:
  def self.css_paths(entries : Enumerable(String)) : Array(String)
    client.css_paths(entries)
  end

  # :nodoc:
  def self.asset_paths : Array(String)
    [] of String
  end

  # Resolves non-CSS asset URLs imported by `entries` using the default client.
  def self.asset_paths(*entries : String) : Array(String)
    client.asset_paths(entries)
  end

  # :ditto:
  def self.asset_paths(entries : Enumerable(String)) : Array(String)
    client.asset_paths(entries)
  end
end
