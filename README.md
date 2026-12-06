# vite-crystal

[![CI](https://github.com/spcbeck/vite-crystal/actions/workflows/ci.yml/badge.svg)](https://github.com/spcbeck/vite-crystal/actions/workflows/ci.yml)
[![Docs](https://img.shields.io/badge/docs-crystaldoc.info-blue)](https://crystaldoc.info/github/spcbeck/vite-crystal)
[![License](https://img.shields.io/github/license/spcbeck/vite-crystal)](LICENSE)

Clean, idiomatic, framework-agnostic [Vite](https://vite.dev/) backend integration for Crystal (`>= 1.21.0`).

`vite-crystal` has **zero third-party runtime dependencies** (Crystal stdlib only) and works with plain `HTTP::Server` + ECR, Kemal, Marten, Athena, or any custom Crystal HTTP stack.

## Features

- **Vite 5–8 manifest support:** Parses `.vite/manifest.json` including `isEntry`, `isDynamicEntry`, `isWorker`, `isWorkerEntry`, `css`, `assets`, and transitive `imports`.
- **Vite-recommended production tag ordering:** Emits `<link rel="stylesheet">` (entry + transitive imports), `<script type="module">` (or `<link rel="stylesheet">` for CSS-only entrypoints), and `<link rel="modulepreload">` — deduplicated across multiple entrypoints and safe against circular import graphs.
- **Dev server & `hot` file auto-detection:** `Vite::Mode::Auto` checks for `public/hot` dynamically (reading the dev server URL directly from it), or pin `Vite::Mode::Development` / `Vite::Mode::Production`.
- **React Fast Refresh support:** Optional `@vitejs/plugin-react` preamble emitted before `@vite/client` in dev mode, or rendered standalone via `react_refresh_tag`.
- **Concurrency-safe by design:** Manifest caching and reloading are guarded by `Sync::RWLock` for `Fiber::ExecutionContext::Parallel`, and `reload!` preserves the previous manifest if reloading fails.
- **Flexible ergonomics:** Both a global `Vite.configure` / `Vite.tags` façade and instantiable `Vite::Client.new` for DI or multi-bundle setups, with `IO`-streaming overloads, CSP `nonce`, `crossorigin`, custom attributes, `base_path`, and CDN `asset_host`.

## Installation

Add `vite` to your `shard.yml`:

```yaml
dependencies:
  vite:
    github: spcbeck/vite-crystal
    version: ~> 0.1.0
```

Run `shards install`, then require `"vite"` in your application.

## Vite Configuration

Configure Vite to emit `.vite/manifest.json` into your backend's public directory (e.g., `public/build`) and disable Vite's own `publicDir` copy behavior so your Crystal app owns `public/`.

> [!IMPORTANT]
> Add `"lib/"` to `server.watch.ignored` in `vite.config.js`. Crystal's `shards install` creates symlinks inside `lib/` that can cause Vite's file watcher to loop or crash if not ignored.

```js
// vite.config.js
import { defineConfig } from "vite";

export default defineConfig({
  publicDir: false,
  server: {
    cors: {
      origin: "http://localhost:3000",
    },
    watch: {
      ignored: ["lib/"],
    },
  },
  build: {
    manifest: true,
    outDir: "public/build",
    rollupOptions: {
      input: ["src/main.ts"],
    },
  },
});
```

For Vite dev server auto-detection in `Mode::Auto`, write the dev server URL to `public/hot` (e.g., via a small plugin or `vite-plugin-laravel`-style hook), or set `c.mode = Vite::Mode::Development` in development.

## Quick Start

```crystal
require "vite"

Vite.configure do |c|
  c.mode = ENV["APP_ENV"]? == "production" ? Vite::Mode::Production : Vite::Mode::Auto
  c.build_dir = "build"
  c.react = true
end

# Optional: fail fast on boot in production if the manifest is missing/invalid
Vite.load_manifest! unless Vite.dev?

# Render all tags for one or more entrypoints
Vite.tags("src/main.tsx", nonce: csp_nonce)

# Or resolve individual asset URLs
Vite.asset_path("src/assets/logo.svg")
```

## Configuration Options

| Property         | Default                   | Description |
| ---------------- | ------------------------- | ----------- |
| `mode`           | `Vite::Mode::Auto`        | `Auto` checks `hot_file` dynamically; `Development` / `Production` pins the mode. |
| `dev_server_url` | `"http://localhost:5173"` | Fallback Vite dev server origin. |
| `public_dir`     | `"public"`                | Public web root used to resolve default `hot` and manifest paths. |
| `build_dir`      | `"build"`                 | Output subdirectory inside `public_dir` and URL prefix in production. |
| `manifest_path`  | `nil`                     | Explicit manifest path; defaults to `<public_dir>/<build_dir>/.vite/manifest.json`. |
| `hot_file`       | `nil`                     | Explicit hot file path; defaults to `<public_dir>/hot`. |
| `asset_host`     | `nil`                     | Optional CDN origin prepended to production URLs (e.g., `"https://cdn.example.com"`). |
| `base_path`      | `""`                      | Optional Vite `base` subpath prefix for dev and prod URLs. |
| `react`          | `false`                   | Automatically prepend the React Refresh preamble in dev `tags` calls. |
| `preload`        | `true`                    | Emit `<link rel="modulepreload">` tags for statically imported chunks in production. |
| `crossorigin`    | `nil`                     | Default `crossorigin` attribute (`true`, `"anonymous"`, `"use-credentials"`, or `nil`). |

## API Overview

All tag helpers exist on both `Vite` (module façade) and `Vite::Client` (instance), return a `String`, and provide an `IO`-streaming overload `(io : IO, ...)` to avoid intermediate string allocations:

- `tags(*entries, nonce: nil, preload: nil, react: nil, crossorigin: nil, attributes: nil)`
- `client_tag(nonce: nil, crossorigin: nil, attributes: nil)` *(dev only)*
- `react_refresh_tag(nonce: nil)` *(dev only)*
- `stylesheet_tags(*entries, ...)`
- `script_tags(*entries, ...)`
- `preload_tags(*entries, ...)` *(prod only)*
- `asset_path(entry)` / `asset_path?(entry)`
- `css_paths(*entries)`
- `asset_paths(*entries)`
- `load_manifest!` / `reload!` / `manifest` / `dev?` / `dev_server_url`

## Framework Examples

### Plain `HTTP::Server` + ECR

```crystal
require "ecr"
require "http/server"
require "vite"

Vite.configure do |c|
  c.mode = ENV["APP_ENV"]? == "production" ? Vite::Mode::Production : Vite::Mode::Development
end

struct LayoutView
  def initialize(@title : String, @nonce : String)
  end

  ECR.def_to_s "views/layout.ecr"
end
```

```erb
<%# views/layout.ecr %>
<!doctype html>
<html>
  <head>
    <meta charset="utf-8">
    <title><%= @title %></title>
    <% Vite.tags(__str__, "src/main.ts", nonce: @nonce) %>
  </head>
  <body>
    <img src="<%= Vite.asset_path("src/assets/logo.svg") %>" alt="Logo">
    <div id="app"></div>
  </body>
</html>
```

### Kemal

```crystal
require "kemal"
require "vite"

Vite.configure do |c|
  c.mode = Kemal.config.env == "production" ? Vite::Mode::Production : Vite::Mode::Development
  c.build_dir = "build"
end

get "/" do |env|
  render "src/views/index.ecr", "src/views/layout.ecr"
end

Kemal.run
```

```erb
<%# src/views/layout.ecr %>
<!doctype html>
<html>
  <head>
    <meta charset="utf-8">
    <%= Vite.tags("src/main.ts", "src/styles/app.css") %>
  </head>
  <body><%= content %></body>
</html>
```

### Marten

Define a thin custom template tag wrapping `Vite`:

```crystal
require "marten"
require "vite"

class ViteTag < Marten::Template::Tag::Base
  include Marten::Template::Tag::CanSplitSmartly

  def initialize(parser : Marten::Template::Parser, source : String)
    parts = split_smartly(source)
    raise Marten::Template::Errors::InvalidSyntax.new("vite tag requires at least one entry") if parts.size < 2

    @entry_expressions = parts[1..].map { |arg| Marten::Template::FilterExpression.new(arg) }
  end

  def render(context : Marten::Template::Context) : String
    entries = @entry_expressions.map { |expr| expr.resolve(context).to_s }
    Vite.tags(entries)
  end
end

Marten::Template::Tag.register("vite", ViteTag)
```

```html
{# templates/base.html #}
<!doctype html>
<html>
  <head>
    {% vite "src/main.ts" %}
  </head>
  <body>{% block content %}{% endblock %}</body>
</html>
```

### Athena (DI-friendly)

Instantiate `Vite::Client` directly as a service without touching global state:

```crystal
vite = Vite::Client.new do |c|
  c.mode = Vite::Mode::Production
  c.build_dir = "build"
end
```

## Development

```sh
crystal tool format --check
crystal spec --order=random
crystal docs
ameba
```

## Contributing

1. Fork it (<https://github.com/spcbeck/vite-crystal/fork>)
2. Create your feature branch (`git checkout -b my-new-feature`)
3. Run `crystal tool format --check`, `crystal spec --order=random`, and `ameba`
4. Commit your changes (`git commit -am 'feat: add some feature'`)
5. Push to the branch (`git push origin my-new-feature`)
6. Create a new Pull Request

## License

MIT — see [LICENSE](LICENSE).
