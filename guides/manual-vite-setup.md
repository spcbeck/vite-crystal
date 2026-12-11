# Manual Vite Configuration (Without `vite-plugin-crystal`)

If you prefer not to install [`vite-plugin-crystal`](https://github.com/spcbeck/vite-plugin-crystal), configure Vite manually so `.vite/manifest.json` lands in `public/build` and Crystal owns `public/`:

> **Important:** Add `"lib/"` to `server.watch.ignored`. Crystal's `shards install` creates symlinks inside `lib/` that can cause Vite's file watcher to loop or crash if watched (`vite-plugin-crystal` handles this automatically).

```js
// vite.config.js
import { defineConfig } from "vite";

export default defineConfig({
  // Let your Crystal app own public/ rather than copying it into public/build
  publicDir: false,
  server: {
    // Allow your backend origin to load ESM modules from Vite in dev
    cors: {
      origin: "http://localhost:3000",
    },
    // Ensure assets referenced in JS/CSS resolve to Vite's origin in dev
    origin: "http://localhost:5173",
    watch: {
      ignored: ["lib/", ".shards/", "bin/"],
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

Import Vite's preload polyfill at the top of your entrypoint (`src/main.ts`) if your app uses code splitting:

```ts
import "vite/modulepreload-polyfill";
```

## Optional: `public/hot` Support for `Vite::Mode::Auto`

When `config.mode` is `Vite::Mode::Auto` (the default), `vite-crystal` checks `public/hot` on disk: if present, it runs in dev mode using the URL stored in that file; otherwise it serves compiled assets from `.vite/manifest.json`.

If you don't pin `Vite::Mode::Development` / `Vite::Mode::Production` via `ENV` and want automatic `public/hot` detection without `vite-plugin-crystal`, add this minimal Vite plugin:

```js
import fs from "node:fs";
import path from "node:path";

function hotFilePlugin(hotPath = "public/hot") {
  return {
    name: "crystal-vite-hot",
    configureServer(server) {
      server.httpServer?.once("listening", () => {
        const addr = server.httpServer.address();
        const url =
          typeof addr === "object" && addr
            ? `http://localhost:${addr.port}`
            : "http://localhost:5173";
        fs.mkdirSync(path.dirname(hotPath), { recursive: true });
        fs.writeFileSync(hotPath, url);
      });
      const cleanup = () => fs.rmSync(hotPath, { force: true });
      process.once("exit", cleanup);
      process.once("SIGINT", () => { cleanup(); process.exit(); });
      process.once("SIGTERM", () => { cleanup(); process.exit(); });
    },
  };
}
```
