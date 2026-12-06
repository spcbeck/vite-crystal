require "../spec_helper"

describe Vite::TagBuilder do
  describe ".css_entry?" do
    it "detects CSS and preprocessor extensions while ignoring query strings" do
      Vite::TagBuilder.css_entry?("src/app.css").should be_true
      Vite::TagBuilder.css_entry?("src/app.scss?inline").should be_true
      Vite::TagBuilder.css_entry?("src/app.postcss").should be_true
      Vite::TagBuilder.css_entry?("src/main.tsx").should be_false
    end
  end

  describe "HTML escaping and attribute rendering" do
    it "escapes URLs, integrity, nonces, crossorigin, and custom attributes" do
      html = String.build do |io|
        Vite::TagBuilder.script_tag(
          io,
          "/build/main.js?a=1&b=\"2\"",
          nonce: "n<1>",
          crossorigin: "use-credentials",
          attributes: {"data-turbo-track" => "reload", "defer" => ""},
          integrity: "sha384-abc&def"
        )
      end

      html.should eq(
        %(<script type="module" src="/build/main.js?a=1&amp;b=&quot;2&quot;" ) +
        %(integrity="sha384-abc&amp;def" nonce="n&lt;1&gt;" crossorigin="use-credentials" ) +
        %(data-turbo-track="reload" defer></script>)
      )
    end

    it "supports boolean crossorigin on stylesheet and preload tags" do
      css_tag = String.build do |io|
        Vite::TagBuilder.stylesheet_tag(io, "/build/app.css", crossorigin: true)
      end
      preload_tag = String.build do |io|
        Vite::TagBuilder.preload_tag(io, "/build/shared.js", crossorigin: true)
      end

      css_tag.should eq(%(<link rel="stylesheet" href="/build/app.css" crossorigin>))
      preload_tag.should eq(%(<link rel="modulepreload" href="/build/shared.js" crossorigin>))
    end

    it "safely encodes react refresh URL inside inline script" do
      html = String.build do |io|
        Vite::TagBuilder.react_refresh_tag(
          io,
          "http://localhost:5173/@react-refresh?foo=1&bar=</script>",
          nonce: "abc123"
        )
      end

      html.should start_with(%(<script type="module" nonce="abc123">\n))
      html.should contain(%(import RefreshRuntime from "http://localhost:5173/@react-refresh?foo=1&bar=<\\/script>"))
      html.should contain("window.__vite_plugin_react_preamble_installed__ = true")
      html.should end_with("</script>")
    end
  end
end
