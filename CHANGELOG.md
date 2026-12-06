# Changelog

All notable changes to this project will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [0.1.0] - Unreleased

### Added
- `Vite::Config` and `Vite::Mode` (`Auto`, `Development`, `Production`) with `hot` file detection, `base_path`, `build_dir`, and CDN `asset_host` support.
- `Vite::Chunk` and `Vite::Manifest` parsing Vite 5–8 `.vite/manifest.json` files (including `isWorker` and `isWorkerEntry`), with eager static-import validation and cycle-safe transitive graph resolution.
- `Vite::TagBuilder` for `IO`-streaming, HTML-escaped `<script type="module">`, `<link rel="stylesheet">`, `<link rel="modulepreload">`, CSS entrypoint detection, CSP `nonce`, `crossorigin`, custom attributes, and `@vitejs/plugin-react` Fast Refresh preamble.
- `Vite::Client` and global `Vite` module façade protected by `Sync::RWLock` for `Fiber::ExecutionContext::Parallel` concurrency safety, plus `load_manifest!` and atomic `reload!`.
