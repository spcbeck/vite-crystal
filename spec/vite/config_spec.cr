require "../spec_helper"

describe Vite::Config do
  it "has sensible defaults" do
    config = Vite::Config.new

    config.mode.should eq(Vite::Mode::Auto)
    config.dev_server_url.should eq("http://localhost:5173")
    config.public_dir.should eq("public")
    config.build_dir.should eq("build")
    config.manifest_path.should be_nil
    config.hot_file.should be_nil
    config.asset_host.should be_nil
    config.base_path.should eq("")
    config.react?.should be_false
    config.preload?.should be_true
    config.crossorigin.should be_nil
  end

  it "supports block configuration" do
    config = Vite::Config.new do |cfg|
      cfg.mode = Vite::Mode::Production
      cfg.build_dir = "/dist/"
      cfg.react = true
      cfg.preload = false
      cfg.crossorigin = "anonymous"
    end

    config.mode.should eq(Vite::Mode::Production)
    config.normalized_build_dir.should eq("dist")
    config.react?.should be_true
    config.preload?.should be_false
    config.crossorigin.should eq("anonymous")
  end

  describe "#resolved_manifest_path" do
    it "defaults to public/build/.vite/manifest.json" do
      config = Vite::Config.new
      config.resolved_manifest_path.should eq("public/build/.vite/manifest.json")
    end

    it "omits empty build_dir without double slashes" do
      config = Vite::Config.new(public_dir: "public", build_dir: "/")
      config.resolved_manifest_path.should eq("public/.vite/manifest.json")
    end

    it "uses explicit manifest_path when provided" do
      config = Vite::Config.new(manifest_path: "/srv/app/manifest.json")
      config.resolved_manifest_path.should eq("/srv/app/manifest.json")
    end
  end

  describe "#resolved_hot_file" do
    it "defaults to public/hot" do
      Vite::Config.new.resolved_hot_file.should eq("public/hot")
    end

    it "uses explicit hot_file when set" do
      Vite::Config.new(hot_file: "tmp/vite.hot").resolved_hot_file.should eq("tmp/vite.hot")
    end
  end

  describe "normalization helpers" do
    it "normalizes slashes and whitespace" do
      config = Vite::Config.new(
        dev_server_url: " http://localhost:5173/ ",
        build_dir: " /assets/build/ ",
        base_path: " /app/ ",
        asset_host: " https://cdn.example.com/ "
      )

      config.normalized_dev_server_url.should eq("http://localhost:5173")
      config.normalized_build_dir.should eq("assets/build")
      config.normalized_base_path.should eq("app")
      config.normalized_asset_host.should eq("https://cdn.example.com")
    end

    it "treats blank asset_host as nil" do
      Vite::Config.new(asset_host: "   ").normalized_asset_host.should be_nil
    end
  end

  describe "#resolved_out_dir" do
    it "combines public_dir and normalized build_dir" do
      Vite::Config.new.resolved_out_dir.should eq("public/build")
      Vite::Config.new(public_dir: "dist", build_dir: "/").resolved_out_dir.should eq("dist")
    end
  end
end
