require "digest/sha256"
require "../spec_helper"

describe Vite::Manifest do
  describe ".from_file and .from_json" do
    it "parses a realistic Vite 8 manifest including worker and legacy fields" do
      manifest = Vite::Manifest.from_file(fixture_path("vite8_manifest.json"))

      main = manifest["src/main.tsx"]
      main.file.should eq("assets/main-BRBmoGS9.js")
      main.entry?.should be_true
      main.dynamic_entry?.should be_false
      main.imports.should eq(["_shared-B7PI925R.js"])
      main.dynamic_imports.should eq(["src/lazy.ts"])

      worker = manifest["_worker_calc-D1a2b3c4.js"]
      worker.worker?.should be_true
      worker.worker_entry?.should be_true
    end

    it "raises ManifestNotFoundError when file does not exist" do
      expect_raises(Vite::ManifestNotFoundError, /missing\.json/) do
        Vite::Manifest.from_file("/nonexistent/path/missing.json")
      end
    end

    it "raises ManifestParseError on invalid JSON" do
      expect_raises(Vite::ManifestParseError, /Invalid Vite manifest/) do
        Vite::Manifest.from_json("{not valid json", "bad.json")
      end
    end

    it "raises ManifestParseError on dangling static imports" do
      json = <<-JSON
        {
          "src/main.ts": {
            "file": "assets/main.js",
            "isEntry": true,
            "imports": ["_missing-chunk.js"]
          }
        }
        JSON

      expect_raises(Vite::ManifestParseError, /_missing-chunk\.js/) do
        Vite::Manifest.from_json(json, "dangling.json")
      end
    end

    it "does not fail when dynamicImports references a missing chunk" do
      json = <<-JSON
        {
          "src/main.ts": {
            "file": "assets/main.js",
            "isEntry": true,
            "dynamicImports": ["src/unbuilt-dynamic.ts"]
          }
        }
        JSON

      manifest = Vite::Manifest.from_json(json)
      manifest["src/main.ts"].dynamic_imports.should eq(["src/unbuilt-dynamic.ts"])
    end
  end

  describe "#[]" do
    it "raises EntryNotFoundError listing sorted available entries" do
      manifest = Vite::Manifest.from_file(fixture_path("vite8_manifest.json"))

      err = expect_raises(Vite::EntryNotFoundError) do
        manifest["src/unknown.ts"]
      end
      err.entry.should eq("src/unknown.ts")
      err.available_entries.should contain("src/main.tsx")
      (err.message || "").should contain("src/main.tsx")
    end
  end

  describe "graph traversal" do
    it "resolves transitive css, preloads, and assets while excluding dynamic imports" do
      manifest = Vite::Manifest.from_file(fixture_path("vite8_manifest.json"))

      manifest.css_files("src/main.tsx").should eq([
        "assets/main-5UjPuW-k.css",
        "assets/vendor-11aa22bb.css",
        "assets/shared-ChJ_j-JJ.css",
      ])

      manifest.preload_files("src/main.tsx").should eq([
        "assets/vendor-C9x2k1aP.js",
        "assets/shared-B7PI925R.js",
      ])

      manifest.asset_files("src/main.tsx").should eq([
        "assets/logo-BuPIv-2h.svg",
        "assets/font-99aa88bb.woff2",
        "assets/texture-BvTte26A.svg",
      ])
    end

    it "deduplicates shared dependencies across multiple entries" do
      manifest = Vite::Manifest.from_file(fixture_path("vite8_manifest.json"))

      manifest.css_files("src/main.tsx", "src/admin.ts").should eq([
        "assets/main-5UjPuW-k.css",
        "assets/vendor-11aa22bb.css",
        "assets/shared-ChJ_j-JJ.css",
        "assets/admin-88ff99aa.css",
      ])

      manifest.preload_files("src/main.tsx", "src/admin.ts").should eq([
        "assets/vendor-C9x2k1aP.js",
        "assets/shared-B7PI925R.js",
      ])
    end

    it "handles CSS-only entrypoints and cssCodeSplit: false style.css" do
      manifest = Vite::Manifest.from_file(fixture_path("css_entry_manifest.json"))

      manifest["src/styles/app.css"].css_file?.should be_true
      manifest.css_files("src/styles/app.css").should eq(["assets/app-1234abcd.css"])
      manifest.css_files("style.css").should eq(["assets/style-5678ef90.css"])
      manifest.preload_files("src/styles/app.css").should be_empty
    end

    it "handles circular static import graphs without infinite loops" do
      manifest = Vite::Manifest.from_file(fixture_path("circular_manifest.json"))

      manifest.imported_chunks("src/a.js").map(&.file).should eq([
        "assets/c-3333.js",
        "assets/b-2222.js",
      ])

      manifest.css_files("src/a.js").should eq([
        "assets/a-1111.css",
        "assets/c-3333.css",
        "assets/b-2222.css",
      ])

      manifest.preload_files("src/a.js").should eq([
        "assets/c-3333.js",
        "assets/b-2222.js",
      ])
    end

    it "returns independent arrays so caller mutations do not affect cached entries" do
      manifest = Vite::Manifest.from_file(fixture_path("vite8_manifest.json"))

      css = manifest.css_files("src/main.tsx")
      css.clear
      manifest.css_files("src/main.tsx").size.should eq(3)

      preloads = manifest.preload_files("src/main.tsx")
      preloads.clear
      manifest.preload_files("src/main.tsx").size.should eq(2)

      assets = manifest.asset_files("src/main.tsx")
      assets.clear
      manifest.asset_files("src/main.tsx").size.should eq(3)
    end
  end

  describe "SRI integrity and manifest hash" do
    it "indexes optional integrity hashes by output file" do
      manifest = Vite::Manifest.from_file(fixture_path("sri_manifest.json"))

      manifest.integrity_for_file("assets/main-BRBmoGS9.js").should eq("sha384-mainjshash")
      manifest.integrity_for_file("assets/shared-B7PI925R.js").should eq("sha384-sharedjshash")
      manifest.integrity_for_file("assets/shared-ChJ_j-JJ.css").should eq("sha384-sharedcsshash")
      manifest.integrity_for_file("assets/app-1234abcd.css").should eq("sha384-appcsshash")
      manifest.integrity_for_file("assets/missing.js").should be_nil
    end

    it "computes a deterministic SHA-256 hash from manifest JSON" do
      raw = File.read(fixture_path("sri_manifest.json"))
      manifest = Vite::Manifest.from_json(raw)

      manifest.hash.should eq(Digest::SHA256.hexdigest(raw))
    end
  end

  describe "edge cases" do
    it "handles empty manifests cleanly and formats EntryNotFoundError with (none)" do
      manifest = Vite::Manifest.from_json("{}")

      err = expect_raises(Vite::EntryNotFoundError, /\(none\)/) do
        manifest["src/main.ts"]
      end
      err.available_entries.should be_empty
    end

    it "detects .css files with query strings, fragments, and uppercase without allocation" do
      json = <<-JSON
        {
          "src/a.css": { "file": "assets/a.CSS?v=1#top", "isEntry": true },
          "src/b.css": { "file": "assets/b.css#frag", "isEntry": true },
          "src/c.js": { "file": "assets/café-1234.js", "isEntry": true }
        }
        JSON

      manifest = Vite::Manifest.from_json(json)
      manifest["src/a.css"].css_file?.should be_true
      manifest["src/b.css"].css_file?.should be_true
      manifest["src/c.js"].css_file?.should be_false
      manifest["src/c.js"].file.should eq("assets/café-1234.js")
    end
  end
end
