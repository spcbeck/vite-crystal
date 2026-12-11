module Vite
  # Concurrency-safe Vite asset resolver and HTML tag emitter.
  #
  # Configuration is snapshotted and normalized on initialization, and resolved
  # manifest reads use lock-free atomic acquire/release semantics so hot-path
  # lookups scale linearly across `Fiber::ExecutionContext::Parallel` threads.
  #
  # ## Example
  #
  # ```
  # client = Vite::Client.new do |cfg|
  #   cfg.mode = Vite::Mode::Production
  #   cfg.build_dir = "build"
  # end
  #
  # client.tags("src/main.tsx", nonce: csp_nonce)
  # client.asset_path("src/assets/logo.svg")
  # ```
  class Client
    # Read-only configuration snapshot used by this client.
    getter config : Config

    @manifest = Atomic(Manifest?).new(nil)
    @manifest_lock = Mutex.new
    @manifest_path : String
    @out_dir : String
    @hot_file : String
    @dev_server_url : String
    @dev_base_prefix : String
    @prod_url_prefix : String
    @script_attributes : Hash(String, String)?
    @style_attributes : Hash(String, String)?
    @preload_attributes : Hash(String, String)?

    # Creates a new `Vite::Client` from `config` (snapshotted on initialization).
    #
    # Optionally accepts a pre-parsed or embedded `manifest` to avoid disk I/O.
    def initialize(config : Config = Config.new, manifest : Manifest? = nil)
      @config = config.dup
      @manifest = Atomic(Manifest?).new(manifest)
      @manifest_path = @config.resolved_manifest_path
      @out_dir = File.expand_path(@config.resolved_out_dir)
      @hot_file = @config.resolved_hot_file
      @dev_server_url = @config.normalized_dev_server_url
      @script_attributes = @config.script_attributes.try(&.dup)
      @style_attributes = @config.style_attributes.try(&.dup)
      @preload_attributes = @config.preload_attributes.try(&.dup)

      base = @config.normalized_base_path
      build = @config.normalized_build_dir

      @dev_base_prefix = base.empty? ? "" : "/#{base}"

      segments = [] of String
      segments << base unless base.empty?
      segments << build unless build.empty?
      relative_prefix = segments.empty? ? "/" : "/#{segments.join('/')}/"

      @prod_url_prefix = if host = @config.normalized_asset_host
                           "#{host}#{relative_prefix}"
                         else
                           relative_prefix
                         end
    end

    # Creates a new `Vite::Client` by yielding a fresh `Vite::Config`.
    #
    # Optionally accepts a pre-parsed or embedded `manifest` (for example,
    # compiled into a single binary via `Manifest.from_json({{ read_file(...) }})`).
    def self.new(manifest : Manifest? = nil, & : Config ->) : self
      config = Config.new
      yield config
      new(config, manifest: manifest)
    end

    # Returns `true` when operating against a Vite dev server.
    def dev? : Bool
      !resolve_dev_origin.nil?
    end

    # Returns the active dev server URL (from the `hot` file in `Mode::Auto` if present,
    # otherwise the configured `dev_server_url`).
    def dev_server_url : String
      resolve_dev_origin || @dev_server_url
    end

    # Returns the cached production manifest, loading and validating it on first access.
    #
    # Safe to call concurrently across fibers under `Fiber::ExecutionContext::Parallel`.
    #
    # Raises `ManifestNotFoundError` if the manifest file does not exist.
    # Raises `ManifestParseError` if the manifest is invalid.
    def manifest : Manifest
      if cached = @manifest.get(:acquire)
        return cached
      end

      @manifest_lock.synchronize do
        @manifest.get(:relaxed) || begin
          loaded = Manifest.from_file(@manifest_path)
          @manifest.set(loaded, :release)
          loaded
        end
      end
    end

    # Eagerly loads and caches the production manifest from disk.
    #
    # Useful at application boot in production to fail fast if the manifest is missing
    # or malformed.
    #
    # Raises `ManifestNotFoundError` or `ManifestParseError` on failure.
    def load_manifest! : Manifest
      loaded = Manifest.from_file(@manifest_path)
      @manifest_lock.synchronize { @manifest.set(loaded, :release) }
      loaded
    end

    # Reloads the production manifest from disk, preserving the previous cached manifest
    # if reading or parsing fails.
    #
    # Raises `ManifestNotFoundError` or `ManifestParseError` if reloading fails.
    def reload! : Nil
      loaded = Manifest.from_file(@manifest_path)
      @manifest_lock.synchronize { @manifest.set(loaded, :release) }
    end

    # Returns the SHA-256 hex digest of the production manifest, or `nil` in dev mode.
    def manifest_hash : String?
      return unless resolve_dev_origin.nil?
      manifest.hash
    end

    # Clears any cached manifest from memory.
    def clear_manifest! : Nil
      @manifest_lock.synchronize { @manifest.set(nil, :release) }
    end

    # :nodoc:
    def tags(
      *,
      nonce : String? = nil,
      preload : Bool? = nil,
      react : Bool? = nil,
      crossorigin : (String | Bool)? = nil,
      attributes : Hash(String, String)? = nil,
    ) : String
      ""
    end

    # Emits all tags needed for `entries` in either dev mode or production mode.
    def tags(
      *entries : String,
      nonce : String? = nil,
      preload : Bool? = nil,
      react : Bool? = nil,
      crossorigin : (String | Bool)? = nil,
      attributes : Hash(String, String)? = nil,
    ) : String
      tags(entries, nonce: nonce, preload: preload, react: react, crossorigin: crossorigin, attributes: attributes)
    end

    # :ditto:
    def tags(
      entries : Enumerable(String),
      nonce : String? = nil,
      preload : Bool? = nil,
      react : Bool? = nil,
      crossorigin : (String | Bool)? = nil,
      attributes : Hash(String, String)? = nil,
    ) : String
      String.build(256) do |io|
        tags(io, entries, nonce: nonce, preload: preload, react: react, crossorigin: crossorigin, attributes: attributes)
      end
    end

    # :nodoc:
    def tags(
      io : IO,
      *,
      nonce : String? = nil,
      preload : Bool? = nil,
      react : Bool? = nil,
      crossorigin : (String | Bool)? = nil,
      attributes : Hash(String, String)? = nil,
    ) : Nil
    end

    # Streams all tags needed for `entries` directly to `io`.
    def tags(
      io : IO,
      *entries : String,
      nonce : String? = nil,
      preload : Bool? = nil,
      react : Bool? = nil,
      crossorigin : (String | Bool)? = nil,
      attributes : Hash(String, String)? = nil,
    ) : Nil
      tags(io, entries, nonce: nonce, preload: preload, react: react, crossorigin: crossorigin, attributes: attributes)
    end

    # :ditto:
    def tags(
      io : IO,
      entries : Enumerable(String),
      nonce : String? = nil,
      preload : Bool? = nil,
      react : Bool? = nil,
      crossorigin : (String | Bool)? = nil,
      attributes : Hash(String, String)? = nil,
    ) : Nil
      return if entries.empty?

      effective_crossorigin = crossorigin.nil? ? @config.crossorigin : crossorigin

      if origin = resolve_dev_origin
        use_react = react.nil? ? @config.react? : react
        emit_dev_tags(io, origin, entries, nonce, use_react, effective_crossorigin, attributes)
      else
        use_preload = preload.nil? ? @config.preload? : preload
        emit_prod_tags(io, entries, nonce, use_preload, effective_crossorigin, attributes)
      end
    end

    # Emits the `@vite/client` script tag in dev mode, or an empty string in production.
    def client_tag(
      nonce : String? = nil,
      crossorigin : (String | Bool)? = nil,
      attributes : Hash(String, String)? = nil,
    ) : String
      String.build { |io| client_tag(io, nonce: nonce, crossorigin: crossorigin, attributes: attributes) }
    end

    # Streams the `@vite/client` script tag to `io` in dev mode.
    def client_tag(
      io : IO,
      nonce : String? = nil,
      crossorigin : (String | Bool)? = nil,
      attributes : Hash(String, String)? = nil,
    ) : Nil
      return unless origin = resolve_dev_origin
      effective_crossorigin = crossorigin.nil? ? @config.crossorigin : crossorigin
      merged = merge_attributes(@script_attributes, attributes)
      TagBuilder.script_tag(io, dev_url(origin, "@vite/client"), nonce, effective_crossorigin, merged)
    end

    # Emits the React Refresh preamble `<script>` in dev mode, or an empty string in production.
    def react_refresh_tag(nonce : String? = nil) : String
      String.build { |io| react_refresh_tag(io, nonce: nonce) }
    end

    # Streams the React Refresh preamble `<script>` to `io` in dev mode.
    def react_refresh_tag(io : IO, nonce : String? = nil) : Nil
      return unless origin = resolve_dev_origin
      TagBuilder.react_refresh_tag(io, dev_url(origin, "@react-refresh"), nonce: nonce)
    end

    # :nodoc:
    def stylesheet_tags(
      *,
      nonce : String? = nil,
      crossorigin : (String | Bool)? = nil,
      attributes : Hash(String, String)? = nil,
    ) : String
      ""
    end

    # Emits `<link rel="stylesheet">` tags for `entries`.
    def stylesheet_tags(
      *entries : String,
      nonce : String? = nil,
      crossorigin : (String | Bool)? = nil,
      attributes : Hash(String, String)? = nil,
    ) : String
      stylesheet_tags(entries, nonce: nonce, crossorigin: crossorigin, attributes: attributes)
    end

    # :ditto:
    def stylesheet_tags(
      entries : Enumerable(String),
      nonce : String? = nil,
      crossorigin : (String | Bool)? = nil,
      attributes : Hash(String, String)? = nil,
    ) : String
      String.build(128) do |io|
        stylesheet_tags(io, entries, nonce: nonce, crossorigin: crossorigin, attributes: attributes)
      end
    end

    # :nodoc:
    def stylesheet_tags(
      io : IO,
      *,
      nonce : String? = nil,
      crossorigin : (String | Bool)? = nil,
      attributes : Hash(String, String)? = nil,
    ) : Nil
    end

    # Streams `<link rel="stylesheet">` tags for `entries` to `io`.
    def stylesheet_tags(
      io : IO,
      *entries : String,
      nonce : String? = nil,
      crossorigin : (String | Bool)? = nil,
      attributes : Hash(String, String)? = nil,
    ) : Nil
      stylesheet_tags(io, entries, nonce: nonce, crossorigin: crossorigin, attributes: attributes)
    end

    # :ditto:
    def stylesheet_tags(
      io : IO,
      entries : Enumerable(String),
      nonce : String? = nil,
      crossorigin : (String | Bool)? = nil,
      attributes : Hash(String, String)? = nil,
    ) : Nil
      return if entries.empty?

      effective_crossorigin = crossorigin.nil? ? @config.crossorigin : crossorigin
      if origin = resolve_dev_origin
        emit_dev_stylesheets(io, origin, entries, nonce, effective_crossorigin, attributes)
      else
        emit_prod_stylesheets(io, entries, nonce, effective_crossorigin, attributes)
      end
    end

    # :nodoc:
    def script_tags(
      *,
      nonce : String? = nil,
      crossorigin : (String | Bool)? = nil,
      attributes : Hash(String, String)? = nil,
    ) : String
      ""
    end

    # Emits `<script type="module">` tags for non-CSS `entries`.
    def script_tags(
      *entries : String,
      nonce : String? = nil,
      crossorigin : (String | Bool)? = nil,
      attributes : Hash(String, String)? = nil,
    ) : String
      script_tags(entries, nonce: nonce, crossorigin: crossorigin, attributes: attributes)
    end

    # :ditto:
    def script_tags(
      entries : Enumerable(String),
      nonce : String? = nil,
      crossorigin : (String | Bool)? = nil,
      attributes : Hash(String, String)? = nil,
    ) : String
      String.build(128) { |io| script_tags(io, entries, nonce: nonce, crossorigin: crossorigin, attributes: attributes) }
    end

    # :nodoc:
    def script_tags(
      io : IO,
      *,
      nonce : String? = nil,
      crossorigin : (String | Bool)? = nil,
      attributes : Hash(String, String)? = nil,
    ) : Nil
    end

    # Streams `<script type="module">` tags for non-CSS `entries` to `io`.
    def script_tags(
      io : IO,
      *entries : String,
      nonce : String? = nil,
      crossorigin : (String | Bool)? = nil,
      attributes : Hash(String, String)? = nil,
    ) : Nil
      script_tags(io, entries, nonce: nonce, crossorigin: crossorigin, attributes: attributes)
    end

    # :ditto:
    def script_tags(
      io : IO,
      entries : Enumerable(String),
      nonce : String? = nil,
      crossorigin : (String | Bool)? = nil,
      attributes : Hash(String, String)? = nil,
    ) : Nil
      return if entries.empty?

      effective_crossorigin = crossorigin.nil? ? @config.crossorigin : crossorigin
      if origin = resolve_dev_origin
        emit_dev_scripts(io, origin, deduplicate(entries), nonce, effective_crossorigin, attributes)
      else
        emit_prod_scripts(io, entries, nonce, effective_crossorigin, attributes)
      end
    end

    # :nodoc:
    def preload_tags(
      *,
      nonce : String? = nil,
      crossorigin : (String | Bool)? = nil,
      attributes : Hash(String, String)? = nil,
    ) : String
      ""
    end

    # Emits `<link rel="modulepreload">` tags for `entries` in production (empty in dev).
    def preload_tags(
      *entries : String,
      nonce : String? = nil,
      crossorigin : (String | Bool)? = nil,
      attributes : Hash(String, String)? = nil,
    ) : String
      preload_tags(entries, nonce: nonce, crossorigin: crossorigin, attributes: attributes)
    end

    # :ditto:
    def preload_tags(
      entries : Enumerable(String),
      nonce : String? = nil,
      crossorigin : (String | Bool)? = nil,
      attributes : Hash(String, String)? = nil,
    ) : String
      String.build(128) { |io| preload_tags(io, entries, nonce: nonce, crossorigin: crossorigin, attributes: attributes) }
    end

    # :nodoc:
    def preload_tags(
      io : IO,
      *,
      nonce : String? = nil,
      crossorigin : (String | Bool)? = nil,
      attributes : Hash(String, String)? = nil,
    ) : Nil
    end

    # Streams `<link rel="modulepreload">` tags for `entries` to `io` in production.
    def preload_tags(
      io : IO,
      *entries : String,
      nonce : String? = nil,
      crossorigin : (String | Bool)? = nil,
      attributes : Hash(String, String)? = nil,
    ) : Nil
      preload_tags(io, entries, nonce: nonce, crossorigin: crossorigin, attributes: attributes)
    end

    # :ditto:
    def preload_tags(
      io : IO,
      entries : Enumerable(String),
      nonce : String? = nil,
      crossorigin : (String | Bool)? = nil,
      attributes : Hash(String, String)? = nil,
    ) : Nil
      return if entries.empty? || !resolve_dev_origin.nil?

      effective_crossorigin = crossorigin.nil? ? @config.crossorigin : crossorigin
      merged = merge_attributes(@preload_attributes, attributes)
      current_manifest = manifest
      files = if entry = single_entry(entries)
                current_manifest.resolved_entry(entry).preloads
              else
                current_manifest.preload_files(deduplicate(entries))
              end

      wrote = false
      files.each do |file|
        wrote = next_tag(io, wrote) do
          TagBuilder.preload_tag_with_prefix(
            io,
            @prod_url_prefix,
            file,
            nonce,
            effective_crossorigin,
            merged,
            integrity: resolve_integrity(current_manifest, file)
          )
        end
      end
    end

    # :nodoc:
    def preload_header(*, crossorigin : (String | Bool)? = nil) : String?
      nil
    end

    # Formats an RFC 8288 HTTP `Link` header value for preloading stylesheets (`rel=preload; as=style`)
    # and statically imported JS chunks (`rel=modulepreload; as=script`) in production.
    #
    # Returns `nil` in dev mode or when `entries` have no stylesheets or preloads.
    # Raises `ArgumentError` if `crossorigin` contains CR/LF characters.
    #
    # ## Example
    #
    # ```
    # if header = client.preload_header("src/main.tsx")
    #   context.response.headers["Link"] = header
    # end
    # ```
    def preload_header(*entries : String, crossorigin : (String | Bool)? = nil) : String?
      preload_header(entries, crossorigin: crossorigin)
    end

    # :ditto:
    def preload_header(entries : Enumerable(String), crossorigin : (String | Bool)? = nil) : String?
      return if entries.empty? || !resolve_dev_origin.nil?

      effective_crossorigin = crossorigin.nil? ? @config.crossorigin : crossorigin
      if effective_crossorigin.is_a?(String) && unsafe_header_value?(effective_crossorigin)
        raise ArgumentError.new("Invalid crossorigin header attribute: contains unsafe characters")
      end

      current_manifest = manifest
      css_files, js_files = resolve_header_files(current_manifest, entries)
      return if css_files.empty? && js_files.empty?

      String.build(256) do |io|
        wrote = false
        css_files.each do |file|
          wrote = append_preload_link(io, wrote, file, "preload", "style", effective_crossorigin)
        end
        js_files.each do |file|
          wrote = append_preload_link(io, wrote, file, "modulepreload", "script", effective_crossorigin)
        end
      end
    end

    # Reads the compiled output file for `entry` from disk (e.g. for inlining critical CSS or SVG).
    #
    # Raises `EntryNotFoundError` if `entry` is absent from the manifest.
    # Raises `Vite::Error` if the file escapes the build directory or does not exist on disk.
    def content(entry : String) : String
      path = safe_output_path(manifest[entry].file)
      begin
        File.read(path)
      rescue File::NotFoundError
        raise Error.new("Vite asset file not found on disk: #{path.inspect}")
      end
    end

    # Reads the compiled output file for `entry` from disk, returning `nil` if `entry`
    # is absent from the manifest or the output file does not exist on disk.
    #
    # Raises `Vite::Error` if the resolved file escapes the configured output directory.
    def content?(entry : String) : String?
      return unless chunk = manifest[entry]?
      path = safe_output_path(chunk.file)
      File.read(path)
    rescue File::NotFoundError
      nil
    end

    # Resolves the URL path for a single entrypoint or static asset.
    #
    # Raises `EntryNotFoundError` in production if `entry` is absent from the manifest.
    #
    # ## Example
    #
    # ```
    # client.asset_path("src/assets/logo.svg")
    # # => "/build/assets/logo-BuPIv-2h.svg"
    # ```
    def asset_path(entry : String) : String
      if origin = resolve_dev_origin
        dev_url(origin, entry)
      else
        prod_url(manifest[entry].file)
      end
    end

    # Resolves the URL path for a single entrypoint or static asset, returning `nil`
    # in production if `entry` is not present in the manifest.
    #
    # ## Example
    #
    # ```
    # if url = client.asset_path?("src/assets/optional-banner.png")
    #   # render banner
    # end
    # ```
    def asset_path?(entry : String) : String?
      if origin = resolve_dev_origin
        dev_url(origin, entry)
      else
        manifest[entry]?.try { |chunk| prod_url(chunk.file) }
      end
    end

    # :nodoc:
    def css_paths : Array(String)
      [] of String
    end

    # Resolves stylesheet URLs for `entries` (and their transitive imports in production).
    def css_paths(*entries : String) : Array(String)
      css_paths(entries)
    end

    # :ditto:
    def css_paths(entries : Enumerable(String)) : Array(String)
      return [] of String if entries.empty?

      if origin = resolve_dev_origin
        deduplicate(entries)
          .select { |entry| TagBuilder.css_entry?(entry) }
          .map { |entry| dev_url(origin, entry) }
      elsif entry = single_entry(entries)
        manifest.resolved_entry(entry).css.map { |file| prod_url(file) }
      else
        manifest.css_files(deduplicate(entries)).map { |file| prod_url(file) }
      end
    end

    # :nodoc:
    def asset_paths : Array(String)
      [] of String
    end

    # Resolves non-CSS asset URLs imported by `entries` in production (empty in dev).
    def asset_paths(*entries : String) : Array(String)
      asset_paths(entries)
    end

    # :ditto:
    def asset_paths(entries : Enumerable(String)) : Array(String)
      return [] of String if entries.empty? || !resolve_dev_origin.nil?

      if entry = single_entry(entries)
        manifest.resolved_entry(entry).assets.map { |file| prod_url(file) }
      else
        manifest.asset_files(deduplicate(entries)).map { |file| prod_url(file) }
      end
    end

    private def emit_dev_tags(
      io : IO,
      origin : String,
      entries : Enumerable(String),
      nonce : String?,
      use_react : Bool,
      crossorigin : (String | Bool)?,
      attributes : Hash(String, String)?,
    ) : Nil
      wrote = false
      if use_react
        wrote = next_tag(io, wrote) do
          TagBuilder.react_refresh_tag(io, dev_url(origin, "@react-refresh"), nonce: nonce)
        end
      end

      wrote = next_tag(io, wrote) do
        TagBuilder.script_tag(
          io,
          dev_url(origin, "@vite/client"),
          nonce,
          crossorigin,
          merge_attributes(@script_attributes, attributes)
        )
      end

      if entry = single_entry(entries)
        next_tag(io, wrote) { emit_dev_entry_tag(io, origin, entry, nonce, crossorigin, attributes) }
      else
        deduplicate(entries).each do |item|
          wrote = next_tag(io, wrote) { emit_dev_entry_tag(io, origin, item, nonce, crossorigin, attributes) }
        end
      end
    end

    private def emit_dev_entry_tag(
      io : IO,
      origin : String,
      entry : String,
      nonce : String?,
      crossorigin : (String | Bool)?,
      attributes : Hash(String, String)?,
    ) : Nil
      url = dev_url(origin, entry)
      if TagBuilder.css_entry?(entry)
        TagBuilder.stylesheet_tag(io, url, nonce, crossorigin, merge_attributes(@style_attributes, attributes))
      else
        TagBuilder.script_tag(io, url, nonce, crossorigin, merge_attributes(@script_attributes, attributes))
      end
    end

    private def emit_dev_stylesheets(
      io : IO,
      origin : String,
      entries : Enumerable(String),
      nonce : String?,
      crossorigin : (String | Bool)?,
      attributes : Hash(String, String)?,
    ) : Nil
      merged = merge_attributes(@style_attributes, attributes)
      wrote = false
      deduplicate(entries).each do |entry|
        next unless TagBuilder.css_entry?(entry)
        wrote = next_tag(io, wrote) do
          TagBuilder.stylesheet_tag(io, dev_url(origin, entry), nonce, crossorigin, merged)
        end
      end
    end

    private def emit_dev_scripts(
      io : IO,
      origin : String,
      entries : Array(String),
      nonce : String?,
      crossorigin : (String | Bool)?,
      attributes : Hash(String, String)?,
    ) : Nil
      merged = merge_attributes(@script_attributes, attributes)
      wrote = false
      entries.each do |entry|
        next if TagBuilder.css_entry?(entry)
        wrote = next_tag(io, wrote) do
          TagBuilder.script_tag(io, dev_url(origin, entry), nonce, crossorigin, merged)
        end
      end
    end

    private def emit_prod_tags(
      io : IO,
      entries : Enumerable(String),
      nonce : String?,
      use_preload : Bool,
      crossorigin : (String | Bool)?,
      attributes : Hash(String, String)?,
    ) : Nil
      if entry = single_entry(entries)
        emit_single_prod_tags(io, entry, nonce, use_preload, crossorigin, attributes)
      else
        unique_entries = deduplicate(entries)
        emit_multi_prod_tags(io, unique_entries, nonce, use_preload, crossorigin, attributes) unless unique_entries.empty?
      end
    end

    private def emit_single_prod_tags(
      io : IO,
      entry : String,
      nonce : String?,
      use_preload : Bool,
      crossorigin : (String | Bool)?,
      attributes : Hash(String, String)?,
    ) : Nil
      current_manifest = manifest
      resolved = current_manifest.resolved_entry(entry)
      wrote = false

      unless resolved.css.empty?
        style_attrs = merge_attributes(@style_attributes, attributes)
        resolved.css.each do |file|
          wrote = next_tag(io, wrote) do
            TagBuilder.stylesheet_tag_with_prefix(
              io,
              @prod_url_prefix,
              file,
              nonce,
              crossorigin,
              style_attrs,
              integrity: resolve_integrity(current_manifest, file)
            )
          end
        end
      end

      unless resolved.chunk.css_file?
        wrote = next_tag(io, wrote) do
          TagBuilder.script_tag_with_prefix(
            io,
            @prod_url_prefix,
            resolved.chunk.file,
            nonce,
            crossorigin,
            merge_attributes(@script_attributes, attributes),
            integrity: resolve_integrity(current_manifest, resolved.chunk.file)
          )
        end
      end

      if use_preload && !resolved.preloads.empty?
        preload_attrs = merge_attributes(@preload_attributes, attributes)
        resolved.preloads.each do |file|
          wrote = next_tag(io, wrote) do
            TagBuilder.preload_tag_with_prefix(
              io,
              @prod_url_prefix,
              file,
              nonce,
              crossorigin,
              preload_attrs,
              integrity: resolve_integrity(current_manifest, file)
            )
          end
        end
      end
    end

    private def emit_multi_prod_tags(
      io : IO,
      entries : Array(String),
      nonce : String?,
      use_preload : Bool,
      crossorigin : (String | Bool)?,
      attributes : Hash(String, String)?,
    ) : Nil
      current_manifest = manifest
      wrote = false
      style_attrs = merge_attributes(@style_attributes, attributes)

      current_manifest.css_files(entries).each do |file|
        wrote = next_tag(io, wrote) do
          TagBuilder.stylesheet_tag_with_prefix(
            io,
            @prod_url_prefix,
            file,
            nonce,
            crossorigin,
            style_attrs,
            integrity: resolve_integrity(current_manifest, file)
          )
        end
      end

      wrote = emit_prod_entry_scripts(io, current_manifest, entries, nonce, crossorigin, attributes, wrote)

      if use_preload
        preload_attrs = merge_attributes(@preload_attributes, attributes)
        current_manifest.preload_files(entries).each do |file|
          wrote = next_tag(io, wrote) do
            TagBuilder.preload_tag_with_prefix(
              io,
              @prod_url_prefix,
              file,
              nonce,
              crossorigin,
              preload_attrs,
              integrity: resolve_integrity(current_manifest, file)
            )
          end
        end
      end
    end

    private def emit_prod_stylesheets(
      io : IO,
      entries : Enumerable(String),
      nonce : String?,
      crossorigin : (String | Bool)?,
      attributes : Hash(String, String)?,
    ) : Nil
      current_manifest = manifest
      files = if entry = single_entry(entries)
                current_manifest.resolved_entry(entry).css
              else
                current_manifest.css_files(deduplicate(entries))
              end

      merged = merge_attributes(@style_attributes, attributes)
      wrote = false
      files.each do |file|
        wrote = next_tag(io, wrote) do
          TagBuilder.stylesheet_tag_with_prefix(
            io,
            @prod_url_prefix,
            file,
            nonce,
            crossorigin,
            merged,
            integrity: resolve_integrity(current_manifest, file)
          )
        end
      end
    end

    private def emit_prod_scripts(
      io : IO,
      entries : Enumerable(String),
      nonce : String?,
      crossorigin : (String | Bool)?,
      attributes : Hash(String, String)?,
    ) : Nil
      current_manifest = manifest
      if entry = single_entry(entries)
        chunk = current_manifest.resolved_entry(entry).chunk
        unless chunk.css_file?
          TagBuilder.script_tag_with_prefix(
            io,
            @prod_url_prefix,
            chunk.file,
            nonce,
            crossorigin,
            merge_attributes(@script_attributes, attributes),
            integrity: resolve_integrity(current_manifest, chunk.file)
          )
        end
      else
        emit_prod_entry_scripts(io, current_manifest, deduplicate(entries), nonce, crossorigin, attributes, false)
      end
    end

    private def emit_prod_entry_scripts(
      io : IO,
      current_manifest : Manifest,
      entries : Array(String),
      nonce : String?,
      crossorigin : (String | Bool)?,
      attributes : Hash(String, String)?,
      wrote : Bool,
    ) : Bool
      merged = merge_attributes(@script_attributes, attributes)
      emitted = Set(String).new
      entries.each do |entry|
        chunk = current_manifest.resolved_entry(entry).chunk
        next if chunk.css_file? || !emitted.add?(chunk.file)

        wrote = next_tag(io, wrote) do
          TagBuilder.script_tag_with_prefix(
            io,
            @prod_url_prefix,
            chunk.file,
            nonce,
            crossorigin,
            merged,
            integrity: resolve_integrity(current_manifest, chunk.file)
          )
        end
      end
      wrote
    end

    private def resolve_integrity(current_manifest : Manifest, file : String) : String?
      return unless @config.integrity?
      current_manifest.integrity_for_file(file)
    end

    private def resolve_header_files(
      current_manifest : Manifest,
      entries : Enumerable(String),
    ) : {Array(String), Array(String)}
      if entry = single_entry(entries)
        resolved = current_manifest.resolved_entry(entry)
        {resolved.css, resolved.preloads}
      else
        unique = deduplicate(entries)
        return {Manifest::EMPTY_STRINGS, Manifest::EMPTY_STRINGS} if unique.empty?
        {current_manifest.css_files(unique), current_manifest.preload_files(unique)}
      end
    end

    private def append_preload_link(
      io : IO,
      wrote : Bool,
      file : String,
      rel : String,
      as_type : String,
      crossorigin : (String | Bool)?,
    ) : Bool
      if unsafe_header_value?(@prod_url_prefix) || unsafe_header_value?(file)
        raise Error.new("Unsafe characters in Link header value")
      end

      io << ", " if wrote
      io << '<' << @prod_url_prefix
      io << (file.starts_with?('/') ? file.lstrip('/') : file)
      io << ">; rel=" << rel << "; as=" << as_type
      case crossorigin
      when true
        io << "; crossorigin"
      when String
        io << "; crossorigin=" << crossorigin unless crossorigin.empty?
      end
      true
    end

    private def unsafe_header_value?(value : String) : Bool
      value.includes?('\r') || value.includes?('\n') || value.includes?('>')
    end

    private def safe_output_path(file : String) : String
      clean_file = file.split(/[?#]/, 2).first
      clean_file = clean_file.lstrip('/') if clean_file.starts_with?('/')
      expanded = File.expand_path(clean_file, @out_dir)
      unless expanded.starts_with?("#{@out_dir}#{File::SEPARATOR}") || expanded == @out_dir
        raise Error.new("Vite asset path escapes build directory: #{file.inspect}")
      end
      expanded
    end

    private def merge_attributes(
      defaults : Hash(String, String)?,
      overrides : Hash(String, String)?,
    ) : Hash(String, String)?
      return overrides unless defaults
      return defaults unless overrides
      defaults.merge(overrides)
    end

    private def next_tag(io : IO, wrote : Bool, & : IO ->) : Bool
      io << '\n' if wrote
      yield io
      true
    end

    private def resolve_dev_origin : String?
      case @config.mode
      when Mode::Development
        @dev_server_url
      when Mode::Production
        nil
      else
        read_hot_file_origin
      end
    end

    private def read_hot_file_origin : String?
      raw = File.read(@hot_file)
      first_line = ""
      raw.each_line do |line|
        trimmed = line.strip
        unless trimmed.empty?
          first_line = trimmed
          break
        end
      end

      return @dev_server_url if first_line.empty?

      url = first_line.rstrip('/')
      unless valid_http_origin?(url)
        raise Error.new("Invalid Vite hot file URL: #{url.inspect}")
      end

      url
    rescue File::NotFoundError
      nil
    end

    private def valid_http_origin?(url : String) : Bool
      lower = url.downcase
      return false unless lower.starts_with?("http://") || lower.starts_with?("https://")
      !url.each_char.any? { |char| char.whitespace? || char.control? }
    end

    private def dev_url(origin : String, path : String) : String
      clean_path = path.starts_with?('/') ? path.lstrip('/') : path
      "#{origin}#{@dev_base_prefix}/#{clean_path}"
    end

    private def prod_url(file : String) : String
      clean_file = file.starts_with?('/') ? file.lstrip('/') : file
      "#{@prod_url_prefix}#{clean_file}"
    end

    private def single_entry(entries : Enumerable(String)) : String?
      if entries.is_a?(Indexable(String)) && entries.size == 1
        entries.unsafe_fetch(0)
      end
    end

    private def deduplicate(entries : Enumerable(String)) : Array(String)
      result = [] of String
      seen = Set(String).new
      entries.each do |entry|
        result << entry if seen.add?(entry)
      end
      result
    end
  end
end
