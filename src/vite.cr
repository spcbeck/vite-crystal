require "sync"
require "./vite/version"
require "./vite/error"
require "./vite/config"
require "./vite/chunk"
require "./vite/manifest"
require "./vite/tag_builder"
require "./vite/client"

# Framework-agnostic Vite backend integration for Crystal.
#
# ## Example
#
# ```
# Vite.configure do |cfg|
#   cfg.mode = Vite::Mode::Production
#   cfg.build_dir = "build"
# end
#
# Vite.tags("src/main.tsx")
# Vite.asset_path("src/assets/logo.svg")
# ```
module Vite
  @@lock = Sync::RWLock.new
  @@client : Client? = nil

  # Configures the default `Vite::Client` instance safely across threads.
  def self.configure(& : Config ->) : Client
    config = Config.new
    yield config
    new_client = Client.new(config)
    @@lock.write { @@client = new_client }
    new_client
  end

  # Returns the default `Vite::Client`, lazily initializing one with default settings if needed.
  def self.client : Client
    cached = @@lock.read { @@client }
    return cached if cached

    @@lock.write do
      @@client ||= Client.new
    end
  end

  # Resets the default `Vite::Client` instance.
  def self.reset! : Nil
    @@lock.write { @@client = nil }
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

  # :ditto:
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

  # :ditto:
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

  # :ditto:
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

  # :ditto:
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

  # :ditto:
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

  # :ditto:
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

  # :ditto:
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

  # :ditto:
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

  # :ditto:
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

  # :ditto:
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
