# vite-crystal

[![CI](https://github.com/spcbeck/vite-crystal/actions/workflows/ci.yml/badge.svg)](https://github.com/spcbeck/vite-crystal/actions/workflows/ci.yml)
[![Docs](https://img.shields.io/badge/docs-github%20pages-blue)](https://spcbeck.github.io/vite-crystal/)
[![License](https://img.shields.io/github/license/spcbeck/vite-crystal)](LICENSE)

Zero-dependency [Vite](https://vite.dev/) (5–8) backend integration for Crystal (`>= 1.16.0`), built for `HTTP::Server`, Kemal, Marten, Athena, or any custom Crystal stack. Looking for a full-stack template? Check out [`crystal-vite-starter`](https://github.com/spcbeck/crystal-vite-starter).

## Quick Start

### 1. Install `vite-crystal` & `vite-plugin-crystal`

```yaml
# shard.yml
dependencies:
  vite:
    github: spcbeck/vite-crystal
    version: ~> 0.4.0
```

```bash
shards install && npm install -D vite-plugin-crystal
```

```ts
// vite.config.ts
import { defineConfig } from "vite";
import crystal from "vite-plugin-crystal";

export default defineConfig({
  plugins: [crystal(["src/main.ts"])],
});
```

### 2. Configure Crystal & Render Tags

```crystal
require "vite"

Vite.configure do |config|
  # Mode::Auto checks for `public/hot` automatically (managed by vite-plugin-crystal)
  config.mode = ENV["APP_ENV"]? == "production" ? Vite::Mode::Production : Vite::Mode::Auto
end

Vite.load_manifest! unless Vite.dev? # Fail fast in production if manifest is missing
```

Call `Vite.tags("src/main.ts")` inside your HTML `<head>`:

- **Development (`npx vite`):** emits `@vite/client` (plus the React Refresh preamble when `config.react = true`) and `<script type="module" src="http://localhost:5173/src/main.ts">`.
- **Production (`npx vite build`):** reads `public/build/.vite/manifest.json` and emits `<link rel="stylesheet">` (entry + transitive imports), `<script type="module">`, and `<link rel="modulepreload">` — deduplicated and cycle-safe.
- **CSS-only entries:** `Vite.tags("src/styles/app.css")` emits `<link rel="stylesheet">` in both modes.

For zero-plugin Vite config, see [Manual Vite Configuration](guides/manual-vite-setup.md). For Kemal, Marten, Athena, and `HTTP::Server` + ECR examples, see [Framework Integrations](guides/frameworks.md).

## Common Recipes

### Split `<head>` & `<body>` Tags

```crystal
# Inside <head>
Vite.stylesheet_tags("src/main.ts")

# Before </body>
Vite.react_refresh_tag
Vite.client_tag
Vite.script_tags("src/main.ts", attributes: {"defer" => ""})
Vite.preload_tags("src/main.ts")
```

*(Stream directly to an `IO` such as ECR's `__str__` with `Vite.tags(__str__, "src/main.ts")` to avoid intermediate string allocations.)*

### CSP Nonces, SRI, `crossorigin`, & Custom Attributes

```crystal
Vite.tags(
  "src/main.ts",
  nonce: request_nonce,
  crossorigin: "anonymous",
  attributes: {"data-turbo-track" => "reload"} # empty value => boolean attribute (e.g., `defer`)
)
```

When your manifest includes `"integrity"` hashes (supported natively by `vite-plugin-crystal`), production tags automatically include `integrity="..."` unless `config.integrity = false`. Set global per-tag defaults with `config.script_attributes`, `config.style_attributes`, and `config.preload_attributes`.

### Static Assets, Inlining, CDNs, & Early Hints

```crystal
logo_url   = Vite.asset_path("src/assets/logo.svg")       # raises EntryNotFoundError if missing
banner_url = Vite.asset_path?("src/assets/promo.png")     # returns nil if missing
inline_css = Vite.content("src/styles/critical.css")      # reads compiled file safely from build dir
early_hint = Vite.preload_header("src/main.ts")           # RFC 8288 Link header value
```

Set `config.asset_host = "https://cdn.example.com"` to prefix production URLs with a CDN origin.

### Single-Binary Embedded Manifests & Hot Reload

```crystal
manifest = Vite::Manifest.from_json({{ read_file("public/build/.vite/manifest.json") }})
Vite.configure(manifest: manifest) { |cfg| cfg.mode = Vite::Mode::Production }

version = Vite.manifest_hash # SHA-256 hex digest (useful for Inertia.js asset versioning)
Vite.reload!                 # Thread-safe reload; keeps live manifest if the new file is invalid
```

### Opt-in Dev Reverse Proxy (`require "vite/proxy"`)

Mount `Vite::DevProxy` to proxy Vite dev requests and HMR WebSockets (`vite-hmr`) through your Crystal server without CORS setup:

```crystal
require "http/server"
require "vite"
require "vite/proxy"

server = HTTP::Server.new([Vite::DevProxy.new]) do |context|
  context.response.content_type = "text/html; charset=utf-8"
  context.response.print(Vite.tags("src/main.ts"))
end
```

### Multi-Bundle / Dependency Injection

Use `Vite::Client.new { |cfg| ... }` instead of the global `Vite` module for isolated tests, DI containers, or multiple Vite builds in one binary. Reads use lock-free atomics safe under `Fiber::ExecutionContext::Parallel`.

## Configuration Options

| Property | Default | Description |
| --- | --- | --- |
| `mode` | `Vite::Mode::Auto` | `Auto` checks `hot_file`; `Development` / `Production` pins the mode. |
| `dev_server_url` | `"http://localhost:5173"` | Fallback Vite dev server origin. |
| `public_dir` | `"public"` | Public web root containing `hot` and compiled assets. |
| `build_dir` | `"build"` | Build subdirectory inside `public_dir` and URL prefix in production. |
| `manifest_path` | `nil` | Custom manifest path (default: `<public_dir>/<build_dir>/.vite/manifest.json`). |
| `hot_file` | `nil` | Custom hot-file path (default: `<public_dir>/hot`). |
| `asset_host` | `nil` | Optional CDN origin prepended to production URLs. |
| `base_path` | `""` | Optional Vite `base` subpath prefix for dev and production URLs. |
| `react` | `false` | Prepend React Refresh preamble before `@vite/client` in dev `tags` calls. |
| `preload` | `true` | Emit `<link rel="modulepreload">` for statically imported JS chunks in production. |
| `integrity` | `true` | Emit SRI `integrity` attributes when present in the manifest. |
| `crossorigin` | `nil` | Default `crossorigin` attribute (`true`, `"anonymous"`, `"use-credentials"`, or `nil`). |
| `script_attributes` | `nil` | Default HTML attributes merged onto `<script type="module">` tags. |
| `style_attributes` | `nil` | Default HTML attributes merged onto `<link rel="stylesheet">` tags. |
| `preload_attributes` | `nil` | Default HTML attributes merged onto `<link rel="modulepreload">` tags. |

## API Summary

Full signatures and docstrings live on [GitHub Pages](https://spcbeck.github.io/vite-crystal/). All helpers exist on both `Vite` and `Vite::Client` (with `(io : IO, ...)` streaming overloads for HTML helpers):

- **HTML tags:** `tags`, `stylesheet_tags`, `script_tags`, `preload_tags`, `client_tag`, `react_refresh_tag`
- **Paths & inline assets:** `asset_path`, `asset_path?`, `content`, `content?`, `css_paths`, `asset_paths`, `preload_header`
- **Lifecycle:** `configure`, `client`, `load_manifest!`, `reload!`, `manifest`, `manifest_hash`, `dev?`, `dev_server_url`
- **Dev proxy:** `Vite::DevProxy` (opt-in via `require "vite/proxy"`)

## Ecosystem

- [`vite-plugin-crystal`](https://github.com/spcbeck/vite-plugin-crystal) — Companion Vite plugin matching `vite-crystal`'s defaults
- [`static-assets`](https://github.com/spcbeck/static-assets) — Production static file middleware with `.br`/`.gz` precompression & immutable cache headers
- [`http-security`](https://github.com/spcbeck/http-security) — Per-request CSP nonces (`CSP.for_vite_dev` / `CSP.strict`) & Fetch Metadata CSRF protection
- [`crystal-vite-starter`](https://github.com/spcbeck/crystal-vite-starter) — Ready-to-clone full-stack starter template

## Development & Contributing

```sh
crystal tool format --check && crystal spec --order=random && ameba && crystal docs
```

Read [CONTRIBUTING.md](CONTRIBUTING.md) and our [Code of Conduct](CODE_OF_CONDUCT.md), or join [GitHub Discussions](https://github.com/spcbeck/vite-crystal/discussions).

## License

MIT — see [LICENSE](LICENSE).
