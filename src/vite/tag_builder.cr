require "html"
require "json"

module Vite
  # Renders HTML tags for Vite dev and production assets directly to an `IO`.
  module TagBuilder
    CSS_EXTENSIONS = Set{".css", ".scss", ".sass", ".less", ".styl", ".stylus", ".pcss", ".postcss"}

    # Returns `true` if `path` has a stylesheet extension (ignoring query strings).
    def self.css_entry?(path : String) : Bool
      ext = File.extname(path.split('?', 2).first).downcase
      CSS_EXTENSIONS.includes?(ext)
    end

    # Writes a `<script type="module">` tag to `io`.
    def self.script_tag(
      io : IO,
      src : String,
      nonce : String? = nil,
      crossorigin : (String | Bool)? = nil,
      attributes : Hash(String, String)? = nil,
    ) : Nil
      io << %(<script type="module" src=") << HTML.escape(src) << '"'
      write_extra_attributes(io, nonce, crossorigin, attributes)
      io << %(></script>)
    end

    # Writes a `<link rel="stylesheet">` tag to `io`.
    def self.stylesheet_tag(
      io : IO,
      href : String,
      nonce : String? = nil,
      crossorigin : (String | Bool)? = nil,
      attributes : Hash(String, String)? = nil,
    ) : Nil
      io << %(<link rel="stylesheet" href=") << HTML.escape(href) << '"'
      write_extra_attributes(io, nonce, crossorigin, attributes)
      io << '>'
    end

    # Writes a `<link rel="modulepreload">` tag to `io`.
    def self.preload_tag(
      io : IO,
      href : String,
      nonce : String? = nil,
      crossorigin : (String | Bool)? = nil,
      attributes : Hash(String, String)? = nil,
    ) : Nil
      io << %(<link rel="modulepreload" href=") << HTML.escape(href) << '"'
      write_extra_attributes(io, nonce, crossorigin, attributes)
      io << '>'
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
        io << %( nonce=") << HTML.escape(nonce) << '"'
      end
      io << ">\n"
      io << "import RefreshRuntime from " << js_url << "\n"
      io << "RefreshRuntime.injectIntoGlobalHook(window)\n"
      io << "window.$RefreshReg$ = () => {}\n"
      io << "window.$RefreshSig$ = () => (type) => type\n"
      io << "window.__vite_plugin_react_preamble_installed__ = true\n"
      io << "</script>"
    end

    private def self.write_extra_attributes(
      io : IO,
      nonce : String?,
      crossorigin : (String | Bool)?,
      attributes : Hash(String, String)?,
    ) : Nil
      if nonce && !nonce.empty?
        io << %( nonce=") << HTML.escape(nonce) << '"'
      end

      case crossorigin
      when true
        io << " crossorigin"
      when String
        unless crossorigin.empty?
          io << %( crossorigin=") << HTML.escape(crossorigin) << '"'
        end
      end

      attributes.try do |attrs|
        attrs.each do |key, value|
          next if key.empty?
          io << ' ' << HTML.escape(key)
          unless value.empty?
            io << %(=") << HTML.escape(value) << '"'
          end
        end
      end
    end
  end
end
