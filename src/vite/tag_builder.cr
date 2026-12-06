require "html"
require "json"

module Vite
  # Renders HTML tags for Vite dev and production assets directly to an `IO`.
  module TagBuilder
    CSS_EXTENSIONS = Set{".css", ".scss", ".sass", ".less", ".styl", ".stylus", ".pcss", ".postcss"}

    # Returns `true` if `path` has a stylesheet extension (ignoring query strings and fragments).
    def self.css_entry?(path : String) : Bool
      ext = File.extname(path.split(/[?#]/, 2).first).downcase
      CSS_EXTENSIONS.includes?(ext)
    end

    # Writes a `<script type="module">` tag to `io`.
    def self.script_tag(
      io : IO,
      src : String,
      nonce : String? = nil,
      crossorigin : (String | Bool)? = nil,
      attributes : Hash(String, String)? = nil,
      integrity : String? = nil,
    ) : Nil
      io << %(<script type="module" src=")
      HTML.escape(src, io)
      io << '"'
      write_extra_attributes(io, nonce, crossorigin, attributes, integrity)
      io << %(></script>)
    end

    # :nodoc:
    def self.script_tag_with_prefix(
      io : IO,
      prefix : String,
      path : String,
      nonce : String? = nil,
      crossorigin : (String | Bool)? = nil,
      attributes : Hash(String, String)? = nil,
      integrity : String? = nil,
    ) : Nil
      io << %(<script type="module" src=")
      write_prefixed_url(io, prefix, path)
      io << '"'
      write_extra_attributes(io, nonce, crossorigin, attributes, integrity)
      io << %(></script>)
    end

    # Writes a `<link rel="stylesheet">` tag to `io`.
    def self.stylesheet_tag(
      io : IO,
      href : String,
      nonce : String? = nil,
      crossorigin : (String | Bool)? = nil,
      attributes : Hash(String, String)? = nil,
      integrity : String? = nil,
    ) : Nil
      write_link_tag(io, "stylesheet", href, nonce, crossorigin, attributes, integrity)
    end

    # :nodoc:
    def self.stylesheet_tag_with_prefix(
      io : IO,
      prefix : String,
      path : String,
      nonce : String? = nil,
      crossorigin : (String | Bool)? = nil,
      attributes : Hash(String, String)? = nil,
      integrity : String? = nil,
    ) : Nil
      write_link_tag_with_prefix(io, "stylesheet", prefix, path, nonce, crossorigin, attributes, integrity)
    end

    # Writes a `<link rel="modulepreload">` tag to `io`.
    def self.preload_tag(
      io : IO,
      href : String,
      nonce : String? = nil,
      crossorigin : (String | Bool)? = nil,
      attributes : Hash(String, String)? = nil,
      integrity : String? = nil,
    ) : Nil
      write_link_tag(io, "modulepreload", href, nonce, crossorigin, attributes, integrity)
    end

    # :nodoc:
    def self.preload_tag_with_prefix(
      io : IO,
      prefix : String,
      path : String,
      nonce : String? = nil,
      crossorigin : (String | Bool)? = nil,
      attributes : Hash(String, String)? = nil,
      integrity : String? = nil,
    ) : Nil
      write_link_tag_with_prefix(io, "modulepreload", prefix, path, nonce, crossorigin, attributes, integrity)
    end

    # Writes the `@vitejs/plugin-react` Fast Refresh preamble `<script type="module">` to `io`.
    def self.react_refresh_tag(
      io : IO,
      refresh_url : String,
      nonce : String? = nil,
    ) : Nil
      js_url = refresh_url.to_json.gsub("</", "<\\/")
      io << %(<script type="module")
      if nonce && !nonce.empty?
        io << %( nonce=")
        HTML.escape(nonce, io)
        io << '"'
      end
      io << ">\n"
      io << "import RefreshRuntime from " << js_url << "\n"
      io << "RefreshRuntime.injectIntoGlobalHook(window)\n"
      io << "window.$RefreshReg$ = () => {}\n"
      io << "window.$RefreshSig$ = () => (type) => type\n"
      io << "window.__vite_plugin_react_preamble_installed__ = true\n"
      io << "</script>"
    end

    private def self.write_link_tag(
      io : IO,
      rel : String,
      href : String,
      nonce : String?,
      crossorigin : (String | Bool)?,
      attributes : Hash(String, String)?,
      integrity : String?,
    ) : Nil
      io << %(<link rel=") << rel << %(" href=")
      HTML.escape(href, io)
      io << '"'
      write_extra_attributes(io, nonce, crossorigin, attributes, integrity)
      io << '>'
    end

    private def self.write_link_tag_with_prefix(
      io : IO,
      rel : String,
      prefix : String,
      path : String,
      nonce : String?,
      crossorigin : (String | Bool)?,
      attributes : Hash(String, String)?,
      integrity : String?,
    ) : Nil
      io << %(<link rel=") << rel << %(" href=")
      write_prefixed_url(io, prefix, path)
      io << '"'
      write_extra_attributes(io, nonce, crossorigin, attributes, integrity)
      io << '>'
    end

    private def self.write_prefixed_url(io : IO, prefix : String, path : String) : Nil
      HTML.escape(prefix, io)
      if path.starts_with?('/')
        bytes = path.to_slice
        idx = 0
        while idx < bytes.size && bytes.unsafe_fetch(idx) == '/'.ord
          idx += 1
        end
        HTML.escape(bytes[idx..], io)
      else
        HTML.escape(path, io)
      end
    end

    private def self.write_extra_attributes(
      io : IO,
      nonce : String?,
      crossorigin : (String | Bool)?,
      attributes : Hash(String, String)?,
      integrity : String? = nil,
    ) : Nil
      if integrity && !integrity.empty?
        io << %( integrity=")
        HTML.escape(integrity, io)
        io << '"'
      end

      if nonce && !nonce.empty?
        io << %( nonce=")
        HTML.escape(nonce, io)
        io << '"'
      end

      case crossorigin
      when true
        io << " crossorigin"
      when String
        unless crossorigin.empty?
          io << %( crossorigin=")
          HTML.escape(crossorigin, io)
          io << '"'
        end
      end

      attributes.try do |attrs|
        attrs.each do |key, value|
          next if key.empty?
          io << ' '
          HTML.escape(key, io)
          unless value.empty?
            io << %(=")
            HTML.escape(value, io)
            io << '"'
          end
        end
      end
    end
  end
end
