require "../spec_helper"

describe Vite::Client do
  describe "dev vs prod mode and hot file detection" do
    it "defaults to prod in Mode::Auto when hot file does not exist" do
      with_temp_dir do |dir|
        client = Vite::Client.new do |config|
          config.public_dir = dir
          config.manifest_path = fixture_path("vite8_manifest.json")
        end

        client.dev?.should be_false
        client.asset_path("src/main.tsx").should eq("/build/assets/main-BRBmoGS9.js")
      end
    end

    it "uses dev mode in Mode::Auto when hot file exists and reads its URL" do
      with_temp_dir do |dir|
        hot_path = File.join(dir, "hot")
        File.write(hot_path, "http://127.0.0.1:5174/\n")

        client = Vite::Client.new do |config|
          config.public_dir = dir
          config.manifest_path = fixture_path("vite8_manifest.json")
        end

        client.dev?.should be_true
        client.dev_server_url.should eq("http://127.0.0.1:5174")
        client.asset_path("src/main.tsx").should eq("http://127.0.0.1:5174/src/main.tsx")

        # Removing the hot file switches back to production dynamically
        File.delete(hot_path)
        client.dev?.should be_false
        client.asset_path("src/main.tsx").should eq("/build/assets/main-BRBmoGS9.js")
      end
    end

    it "falls back to configured dev_server_url when hot file is empty" do
      with_temp_dir do |dir|
        File.write(File.join(dir, "hot"), "   \n")
        client = Vite::Client.new do |config|
          config.public_dir = dir
          config.dev_server_url = "http://localhost:5179/"
        end

        client.dev?.should be_true
        client.dev_server_url.should eq("http://localhost:5179")
      end
    end

    it "ignores hot file in Mode::Production" do
      with_temp_dir do |dir|
        File.write(File.join(dir, "hot"), "http://localhost:5173")
        client = Vite::Client.new do |config|
          config.mode = Vite::Mode::Production
          config.public_dir = dir
          config.manifest_path = fixture_path("vite8_manifest.json")
        end

        client.dev?.should be_false
        client.asset_path("src/main.tsx").should eq("/build/assets/main-BRBmoGS9.js")
      end
    end
  end

  describe "dev mode tags" do
    it "emits react preamble, client, and JS/CSS entry tags without loading manifest" do
      client = Vite::Client.new do |config|
        config.mode = Vite::Mode::Development
        config.manifest_path = "/nonexistent/should-not-read.json"
        config.react = true
        config.base_path = "/app/"
      end

      output = client.tags("src/main.tsx", "src/styles/app.css", "src/main.tsx", nonce: "xyz")
      lines = output.split('\n')

      output.should contain(%(<script type="module" nonce="xyz">\nimport RefreshRuntime from "http://localhost:5173/app/@react-refresh"))
      lines.should contain(%(<script type="module" src="http://localhost:5173/app/@vite/client" nonce="xyz"></script>))
      lines.should contain(%(<script type="module" src="http://localhost:5173/app/src/main.tsx" nonce="xyz"></script>))
      lines.should contain(%(<link rel="stylesheet" href="http://localhost:5173/app/src/styles/app.css" nonce="xyz">))
      output.scan("src/main.tsx").size.should eq(1)
    end

    it "supports granular dev helpers and empty production fallbacks" do
      dev_client = Vite::Client.new(Vite::Config.new(mode: Vite::Mode::Development))
      dev_client.client_tag.should eq(%(<script type="module" src="http://localhost:5173/@vite/client"></script>))
      dev_client.react_refresh_tag.should contain("@react-refresh")
      dev_client.stylesheet_tags("src/main.ts", "src/app.css").should eq(
        %(<link rel="stylesheet" href="http://localhost:5173/src/app.css">)
      )
      dev_client.script_tags("src/main.ts", "src/app.css").should eq(
        %(<script type="module" src="http://localhost:5173/src/main.ts"></script>)
      )
      dev_client.preload_tags("src/main.ts").should eq("")
      dev_client.css_paths("src/main.ts", "src/app.css").should eq(["http://localhost:5173/src/app.css"])
      dev_client.asset_paths("src/main.ts").should be_empty
    end
  end

  describe "production mode tags and URLs" do
    it "emits stylesheets, entry scripts, and modulepreloads in recommended order" do
      client = Vite::Client.new do |config|
        config.mode = Vite::Mode::Production
        config.manifest_path = fixture_path("vite8_manifest.json")
      end

      output = client.tags("src/main.tsx", "src/admin.ts")
      output.should eq(
        [
          %(<link rel="stylesheet" href="/build/assets/main-5UjPuW-k.css">),
          %(<link rel="stylesheet" href="/build/assets/vendor-11aa22bb.css">),
          %(<link rel="stylesheet" href="/build/assets/shared-ChJ_j-JJ.css">),
          %(<link rel="stylesheet" href="/build/assets/admin-88ff99aa.css">),
          %(<script type="module" src="/build/assets/main-BRBmoGS9.js"></script>),
          %(<script type="module" src="/build/assets/admin-gkvgaI9m.js"></script>),
          %(<link rel="modulepreload" href="/build/assets/vendor-C9x2k1aP.js">),
          %(<link rel="modulepreload" href="/build/assets/shared-B7PI925R.js">),
        ].join('\n')
      )
    end

    it "supports CSS-only entrypoints in production without emitting a script tag" do
      client = Vite::Client.new do |config|
        config.mode = Vite::Mode::Production
        config.manifest_path = fixture_path("css_entry_manifest.json")
      end

      client.tags("src/styles/app.css").should eq(
        %(<link rel="stylesheet" href="/build/assets/app-1234abcd.css">)
      )
      client.tags("style.css").should eq(
        %(<link rel="stylesheet" href="/build/assets/style-5678ef90.css">)
      )
      client.stylesheet_tags("style.css").should eq(
        %(<link rel="stylesheet" href="/build/assets/style-5678ef90.css">)
      )
      client.script_tags("src/styles/app.css").should eq("")
      client.script_tags("style.css").should eq("")
    end

    it "supports non-Indexable single-element Enumerable inputs" do
      client = Vite::Client.new do |config|
        config.mode = Vite::Mode::Production
        config.manifest_path = fixture_path("vite8_manifest.json")
      end

      client.tags(Set{"src/main.tsx"}).should eq(client.tags("src/main.tsx"))
    end

    it "respects asset_host, base_path, empty build_dir, and preload: false" do
      client = Vite::Client.new do |config|
        config.mode = Vite::Mode::Production
        config.manifest_path = fixture_path("vite8_manifest.json")
        config.asset_host = "https://cdn.example.com/"
        config.base_path = "/app/"
        config.build_dir = "build"
        config.preload = false
      end

      client.asset_path("src/assets/hero.png").should eq("https://cdn.example.com/app/build/assets/hero-ab12cd34.png")
      client.css_paths("src/main.tsx").first.should eq("https://cdn.example.com/app/build/assets/main-5UjPuW-k.css")
      client.asset_paths("src/main.tsx").first.should eq("https://cdn.example.com/app/build/assets/logo-BuPIv-2h.svg")

      output = client.tags("src/main.tsx")
      output.should_not contain("modulepreload")
      client.preload_tags("src/main.tsx").should contain(
        %(<link rel="modulepreload" href="https://cdn.example.com/app/build/assets/shared-B7PI925R.js">)
      )
      client.client_tag.should eq("")
      client.react_refresh_tag.should eq("")
    end

    it "streams directly to an IO without trailing newline and handles empty entries" do
      client = Vite::Client.new do |config|
        config.mode = Vite::Mode::Production
        config.manifest_path = fixture_path("vite8_manifest.json")
        config.build_dir = ""
      end

      io = IO::Memory.new
      client.tags(io)
      client.tags.should eq("")
      client.css_paths.should be_empty
      client.asset_paths.should be_empty
      io.to_s.should eq("")

      client.tags(io, "src/main.tsx", preload: false)
      io.to_s.should contain(%(href="/assets/main-5UjPuW-k.css"))
      io.to_s.ends_with?("\n").should be_false
    end
  end

  describe "#reload!" do
    it "reloads a changed manifest and preserves the previous manifest if reload fails" do
      with_temp_dir do |dir|
        manifest_file = File.join(dir, "manifest.json")
        File.write(manifest_file, <<-JSON)
          {
            "src/main.ts": { "file": "assets/main-v1.js", "isEntry": true }
          }
          JSON

        client = Vite::Client.new do |config|
          config.mode = Vite::Mode::Production
          config.manifest_path = manifest_file
        end

        client.asset_path("src/main.ts").should eq("/build/assets/main-v1.js")

        File.write(manifest_file, "{corrupt json")
        expect_raises(Vite::ManifestParseError) { client.reload! }
        client.asset_path("src/main.ts").should eq("/build/assets/main-v1.js")

        File.write(manifest_file, <<-JSON)
          {
            "src/main.ts": { "file": "assets/main-v2.js", "isEntry": true }
          }
          JSON

        client.reload!
        client.asset_path("src/main.ts").should eq("/build/assets/main-v2.js")
      end
    end
  end

  describe "#asset_path?" do
    it "returns nil for missing entries in production and returns dev URL in dev mode" do
      prod_client = Vite::Client.new do |config|
        config.mode = Vite::Mode::Production
        config.manifest_path = fixture_path("vite8_manifest.json")
      end

      prod_client.asset_path?("src/main.tsx").should eq("/build/assets/main-BRBmoGS9.js")
      prod_client.asset_path?("src/missing.tsx").should be_nil

      dev_client = Vite::Client.new do |config|
        config.mode = Vite::Mode::Development
      end

      dev_client.asset_path?("src/any.tsx").should eq("http://localhost:5173/src/any.tsx")
    end
  end

  describe "SRI integrity" do
    it "emits integrity attributes on stylesheets, scripts, and preloads when present" do
      client = Vite::Client.new do |config|
        config.mode = Vite::Mode::Production
        config.manifest_path = fixture_path("sri_manifest.json")
      end

      client.tags("src/main.tsx").should eq(
        [
          %(<link rel="stylesheet" href="/build/assets/main-5UjPuW-k.css">),
          %(<link rel="stylesheet" href="/build/assets/shared-ChJ_j-JJ.css" integrity="sha384-sharedcsshash">),
          %(<script type="module" src="/build/assets/main-BRBmoGS9.js" integrity="sha384-mainjshash"></script>),
          %(<link rel="modulepreload" href="/build/assets/shared-B7PI925R.js" integrity="sha384-sharedjshash">),
        ].join('\n')
      )

      client.tags("src/styles/app.css").should eq(
        %(<link rel="stylesheet" href="/build/assets/app-1234abcd.css" integrity="sha384-appcsshash">)
      )
    end

    it "omits integrity attributes when config.integrity is false" do
      client = Vite::Client.new do |config|
        config.mode = Vite::Mode::Production
        config.manifest_path = fixture_path("sri_manifest.json")
        config.integrity = false
      end

      client.tags("src/main.tsx").should_not contain("integrity=")
    end
  end

  describe "embedded manifest and manifest_hash" do
    it "operates purely in memory when passed a pre-parsed Manifest" do
      embedded = Vite::Manifest.from_file(fixture_path("vite8_manifest.json"))
      client = Vite::Client.new(manifest: embedded) do |config|
        config.mode = Vite::Mode::Production
        config.manifest_path = "/nonexistent/should-never-be-read.json"
      end

      client.asset_path("src/main.tsx").should eq("/build/assets/main-BRBmoGS9.js")
      client.manifest_hash.should eq(embedded.hash)
    end

    it "returns nil for manifest_hash in dev mode and updates on reload!" do
      dev_client = Vite::Client.new(Vite::Config.new(mode: Vite::Mode::Development))
      dev_client.manifest_hash.should be_nil

      with_temp_dir do |dir|
        manifest_file = File.join(dir, "manifest.json")
        File.write(manifest_file, %({"src/main.ts": {"file": "assets/main-v1.js", "isEntry": true}}))

        client = Vite::Client.new do |config|
          config.mode = Vite::Mode::Production
          config.manifest_path = manifest_file
        end

        hash_v1 = client.manifest_hash
        hash_v1.should_not be_nil

        File.write(manifest_file, %({"src/main.ts": {"file": "assets/main-v2.js", "isEntry": true}}))
        client.reload!
        client.manifest_hash.should_not eq(hash_v1)
      end
    end
  end

  describe "#preload_header" do
    it "returns nil in dev mode or when entries have no CSS or preloads" do
      dev_client = Vite::Client.new(Vite::Config.new(mode: Vite::Mode::Development))
      dev_client.preload_header("src/main.tsx").should be_nil

      prod_client = Vite::Client.new do |config|
        config.mode = Vite::Mode::Production
        config.manifest_path = fixture_path("css_entry_manifest.json")
      end
      prod_client.preload_header.should be_nil
      prod_client.preload_header("src/main.ts").should be_nil
    end

    it "formats RFC 8288 Link header entries with optional crossorigin and asset_host" do
      client = Vite::Client.new do |config|
        config.mode = Vite::Mode::Production
        config.manifest_path = fixture_path("vite8_manifest.json")
        config.asset_host = "https://cdn.example.com"
        config.crossorigin = "anonymous"
      end

      header = client.preload_header("src/main.tsx", "src/admin.ts")
      header.should eq(
        [
          "</build/assets/main-5UjPuW-k.css>; rel=preload; as=style; crossorigin=anonymous",
          "</build/assets/vendor-11aa22bb.css>; rel=preload; as=style; crossorigin=anonymous",
          "</build/assets/shared-ChJ_j-JJ.css>; rel=preload; as=style; crossorigin=anonymous",
          "</build/assets/admin-88ff99aa.css>; rel=preload; as=style; crossorigin=anonymous",
          "</build/assets/vendor-C9x2k1aP.js>; rel=modulepreload; as=script; crossorigin=anonymous",
          "</build/assets/shared-B7PI925R.js>; rel=modulepreload; as=script; crossorigin=anonymous",
        ].map { |item| item.sub("</build/", "<https://cdn.example.com/build/") }.join(", ")
      )

      bool_header = client.preload_header("src/main.tsx", crossorigin: true)
      (bool_header || "").should contain("; rel=modulepreload; as=script; crossorigin")

      no_co_header = client.preload_header("src/main.tsx", crossorigin: false)
      (no_co_header || "").should_not contain("crossorigin")
    end

    it "rejects unsafe CR/LF characters in crossorigin or Link values" do
      client = Vite::Client.new do |config|
        config.mode = Vite::Mode::Production
        config.manifest_path = fixture_path("vite8_manifest.json")
      end

      expect_raises(ArgumentError, /unsafe/) do
        client.preload_header("src/main.tsx", crossorigin: "anonymous\r\nX-Injected: 1")
      end

      bad_manifest = Vite::Manifest.from_json(
        %({"src/main.ts": {"file": "assets/main.js", "isEntry": true, "css": ["assets/bad>style.css"]}})
      )
      bad_client = Vite::Client.new(Vite::Config.new(mode: Vite::Mode::Production), manifest: bad_manifest)
      expect_raises(Vite::Error, /Unsafe characters/) do
        bad_client.preload_header("src/main.ts")
      end
    end
  end

  describe "hot file edge cases and validation" do
    it "reads the first non-empty line from a multiline hot file" do
      with_temp_dir do |dir|
        File.write(File.join(dir, "hot"), "\nhttp://localhost:5175/\n# trailing comment\n")
        client = Vite::Client.new(Vite::Config.new(public_dir: dir))

        client.dev?.should be_true
        client.dev_server_url.should eq("http://localhost:5175")
      end
    end

    it "rejects non-HTTP or control-character URLs in hot file" do
      with_temp_dir do |dir|
        File.write(File.join(dir, "hot"), "javascript:alert(1)\n")
        client = Vite::Client.new(Vite::Config.new(public_dir: dir))

        expect_raises(Vite::Error, /Invalid Vite hot file URL/) { client.dev? }
      end
    end
  end

  describe "crossorigin overrides and per-tag-type attributes" do
    it "allows per-call crossorigin: false to override config.crossorigin" do
      client = Vite::Client.new do |config|
        config.mode = Vite::Mode::Production
        config.manifest_path = fixture_path("vite8_manifest.json")
        config.crossorigin = "anonymous"
      end

      client.tags("src/main.tsx", crossorigin: false).should_not contain("crossorigin")
    end

    it "applies script_attributes, style_attributes, and preload_attributes with per-call override" do
      client = Vite::Client.new do |config|
        config.mode = Vite::Mode::Production
        config.manifest_path = fixture_path("vite8_manifest.json")
        config.script_attributes = {"defer" => "", "data-role" => "app"}
        config.style_attributes = {"media" => "screen"}
        config.preload_attributes = {"data-preload" => "yes"}
      end

      output = client.tags("src/main.tsx")
      lines = output.split('\n')

      lines[0].should contain(%(<link rel="stylesheet" href="/build/assets/main-5UjPuW-k.css" media="screen">))
      lines[3].should eq(%(<script type="module" src="/build/assets/main-BRBmoGS9.js" defer data-role="app"></script>))
      lines[4].should eq(
        %(<link rel="modulepreload" href="/build/assets/vendor-C9x2k1aP.js" data-preload="yes">)
      )

      overridden = client.script_tags("src/main.tsx", attributes: {"data-role" => "override"})
      overridden.should eq(
        %(<script type="module" src="/build/assets/main-BRBmoGS9.js" defer data-role="override"></script>)
      )
    end
  end

  describe "#content and #content?" do
    it "reads compiled asset contents safely and guards against path traversal" do
      with_temp_dir do |dir|
        out_dir = File.join(dir, "build", "assets")
        Dir.mkdir_p(out_dir)
        File.write(File.join(out_dir, "app-1234.css"), "body { color: #000; }\n")
        File.write(File.join(dir, "secret.txt"), "top-secret")

        manifest = Vite::Manifest.from_json(<<-JSON)
          {
            "src/app.css": { "file": "assets/app-1234.css", "isEntry": true },
            "src/missing.css": { "file": "assets/missing.css", "isEntry": true },
            "src/evil.txt": { "file": "../secret.txt", "isEntry": true }
          }
          JSON

        client = Vite::Client.new(manifest: manifest) do |config|
          config.mode = Vite::Mode::Production
          config.public_dir = dir
          config.build_dir = "build"
        end

        client.content("src/app.css").should eq("body { color: #000; }\n")
        client.content?("src/app.css").should eq("body { color: #000; }\n")
        client.content?("src/missing.css").should be_nil
        client.content?("src/absent.css").should be_nil

        expect_raises(Vite::Error, /not found on disk/) { client.content("src/missing.css") }
        expect_raises(Vite::EntryNotFoundError) { client.content("src/absent.css") }
        expect_raises(Vite::Error, /escapes build directory/) { client.content("src/evil.txt") }
        expect_raises(Vite::Error, /escapes build directory/) { client.content?("src/evil.txt") }
      end
    end
  end

  describe "Vite module façade" do
    it "configures and delegates safely" do
      Vite::VERSION.should eq("0.4.1")

      with_temp_dir do |dir|
        out_dir = File.join(dir, "build", "assets")
        Dir.mkdir_p(out_dir)
        File.write(File.join(out_dir, "main-BRBmoGS9.js"), "console.log('ok');")

        embedded = Vite::Manifest.from_file(fixture_path("vite8_manifest.json"))
        Vite.configure(manifest: embedded) do |config|
          config.mode = Vite::Mode::Production
          config.public_dir = dir
          config.manifest_path = "/nonexistent/not-read.json"
        end

        Vite.dev?.should be_false
        Vite.manifest_hash.should eq(embedded.hash)
        Vite.asset_path("src/main.tsx").should eq("/build/assets/main-BRBmoGS9.js")
        Vite.asset_path?("src/main.tsx").should eq("/build/assets/main-BRBmoGS9.js")
        Vite.asset_path?("src/missing.tsx").should be_nil
        Vite.content("src/main.tsx").should eq("console.log('ok');")
        Vite.content?("src/missing.tsx").should be_nil
        Vite.tags("src/main.tsx").should contain("/build/assets/main-BRBmoGS9.js")
        Vite.tags.should eq("")
        Vite.stylesheet_tags("src/main.tsx").should contain("main-5UjPuW-k.css")
        Vite.script_tags("src/main.tsx").should contain("main-BRBmoGS9.js")
        Vite.preload_tags("src/main.tsx").should contain("shared-B7PI925R.js")
        (Vite.preload_header("src/main.tsx") || "").should contain("rel=modulepreload; as=script")
        Vite.preload_header.should be_nil
        Vite.css_paths("src/main.tsx").size.should eq(3)
        Vite.asset_paths("src/main.tsx").size.should eq(3)
      end
    end
  end
end
