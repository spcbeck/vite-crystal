# Changelog

All notable changes to this project will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [0.4.1] - 2026-12-05

### Fixed
- Broadened Crystal compatibility to `>= 1.16.0, < 2.0.0` by switching from `Sync::Mutex` (`require "sync"`) to prelude `Mutex` (which aliases `Sync::Mutex` on Crystal `1.21+`) and guarding Crystal `1.20+` WebSocket subprotocol and `1.21+` `Fiber::ExecutionContext::Parallel` spec APIs — resolving `crystaldoc.info` documentation builds on Crystal `1.16.3`.

## [0.4.0] - 2026-12-05

### Added
- WebSocket HMR proxying in `Vite::DevProxy` (`Sec-WebSocket-Protocol: vite-hmr` subprotocol negotiation, bidirectional text/binary/ping/pong/close forwarding, passthrough for non-Vite app WebSockets and production mode, and `502` on unreachable upstream).
- Conditional `{% if flag?(:docs) %}` require for `Vite::DevProxy` in `src/vite.cr` so `crystal docs` / `crystaldoc.info` indexes `Vite::DevProxy` without adding HTTP server, client, or WebSocket dependencies to runtime `require "vite"`.

## [0.3.0] - 2026-12-05

### Added
- `Client#content` / `content?` and `Vite.content` / `content?` for safely reading compiled assets from disk (e.g. inline critical CSS/SVG) with path-traversal protection against `<public_dir>/<build_dir>`.
- Per-tag-type default attribute options (`Config#script_attributes`, `style_attributes`, `preload_attributes`), merged with per-call `attributes` overrides.
- Opt-in `Vite::DevProxy` (`require "vite/proxy"`) `HTTP::Handler` for proxying Vite dev-server requests through a Crystal backend without CORS setup.
- `Config#resolved_out_dir` helper.

### Changed
- Replaced `Chunk#css_file?` string splitting with a zero-allocation byte-slice check ignoring `?query` and `#hash` fragments, bringing `Client#tags(io, single)` to `0.0 B/call`.
- Hardened `hot` file parsing (takes first non-empty line and rejects non-HTTP(S) or control-character URLs) and `preload_header` (rejects CR/LF/`>` header injection).

### Fixed
- Fixed the `README.md` plain `HTTP::Server` example to pass `[static_handler]` with a block handler so it compiles cleanly on Crystal.

## [0.2.0] - 2026-12-05

### Added
- Subresource Integrity (`integrity`) attribute emission on production stylesheets, entry scripts, and modulepreloads (`Chunk#integrity`, `Config#integrity?`, `Manifest#integrity_for_file`).
- Embedded single-binary manifest support via `Vite::Client.new(manifest: ...)` and `Vite.configure(manifest: ...)`.
- SHA-256 `Manifest#hash` and `Client#manifest_hash` / `Vite.manifest_hash`.
- RFC 8288 HTTP `Link` `preload_header` helper on `Vite::Client` and `Vite`.
- Non-raising `Client#asset_path?` / `Vite.asset_path?`, plus expanded `README.md` examples and framework integration guides.

### Changed
- Precomputed per-entry dependency graphs (`ResolvedEntry`) in `Vite::Manifest` at initialization time.
- Switched `Vite::TagBuilder` to zero-allocation streaming `HTML.escape(str, io)` and `*_with_prefix` URL emission.
- Replaced `Sync::RWLock` reads with lock-free `Atomic` (`:acquire`/`:release`) reads and `Sync::Mutex` writes in `Vite::Client` and `Vite`, plus single-entry fast paths.

## [0.1.0] - 2026-12-05

### Added
- `Vite::Config` and `Vite::Mode` (`Auto`, `Development`, `Production`) with `hot` file detection, `base_path`, `build_dir`, and CDN `asset_host` support.
- `Vite::Chunk` and `Vite::Manifest` parsing Vite 5–8 `.vite/manifest.json` files (including `isWorker` and `isWorkerEntry`), with eager static-import validation and cycle-safe transitive graph resolution.
- `Vite::TagBuilder` for `IO`-streaming, HTML-escaped `<script type="module">`, `<link rel="stylesheet">`, `<link rel="modulepreload">`, CSS entrypoint detection, CSP `nonce`, `crossorigin`, custom attributes, and `@vitejs/plugin-react` Fast Refresh preamble.
- `Vite::Client` and global `Vite` module façade protected by `Sync::RWLock` for `Fiber::ExecutionContext::Parallel` concurrency safety, plus `load_manifest!` and atomic `reload!`.
