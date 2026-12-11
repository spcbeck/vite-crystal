# Framework Integrations

`vite-crystal` works with any Crystal HTTP server or web framework. Prefer the global `Vite` module for single-bundle apps, or instantiate `Vite::Client` directly for dependency injection and multi-bundle setups.

- [Plain `HTTP::Server` + ECR](#plain-httpserver--ecr)
- [Kemal](#kemal)
- [Marten](#marten)
- [Athena (`Vite::Client` DI)](#athena-viteclient-di)

---

## Plain `HTTP::Server` + ECR

Plain `HTTP::Server` does **not** serve static files from `public/` on its own. Mount [`static-assets`](https://github.com/spcbeck/static-assets) (for Brotli/Gzip precompression and immutable cache headers) or `HTTP::StaticFileHandler` in production:

```crystal
# src/server.cr
require "ecr"
require "http/server"
require "vite"

Vite.configure do |config|
  config.mode = ENV["APP_ENV"]? == "production" ? Vite::Mode::Production : Vite::Mode::Auto
end

Vite.load_manifest! unless Vite.dev?

struct HomePage
  def initialize(@title : String, @nonce : String)
  end

  ECR.def_to_s "views/layout.ecr"
end

static_handler = HTTP::StaticFileHandler.new("public", directory_listing: false)
server = HTTP::Server.new([static_handler]) do |context|
  context.response.content_type = "text/html; charset=utf-8"
  HomePage.new("My App", "req-nonce-123").to_s(context.response)
end
server.bind_tcp(3000)
server.listen
```

```erb
<%# views/layout.ecr %>
<!doctype html>
<html>
  <head>
    <meta charset="utf-8">
    <title><%= @title %></title>
    <%= Vite.tags("src/main.ts", nonce: @nonce) %>
    <%# Zero-allocation option: stream directly to ECR's internal IO buffer (`__str__`): %>
    <%# <% Vite.tags(__str__, "src/main.ts", nonce: @nonce) %> %>
  </head>
  <body>
    <img src="<%= Vite.asset_path("src/assets/logo.svg") %>" alt="Logo">
    <div id="app"></div>
  </body>
</html>
```

For a full reference app combining `vite-crystal`, `static-assets`, `http-security`, and `jsonapi-crystal`, see [`crystal-vite-starter`](https://github.com/spcbeck/crystal-vite-starter).

---

## Kemal

Kemal serves `./public` automatically, so pointing Vite's `build.outDir` at `public/build` requires no extra static middleware:

```crystal
# src/app.cr
require "kemal"
require "vite"

Vite.configure do |config|
  config.mode = Kemal.config.env == "production" ? Vite::Mode::Production : Vite::Mode::Development
  config.build_dir = "build"
end

Vite.load_manifest! unless Vite.dev?

get "/" do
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

Run `npx vite` and `crystal run src/app.cr` during development; run `npx vite build && KEMAL_ENV=production crystal run src/app.cr` to test production locally.

---

## Marten

Define and register a `Marten::Template::Tag::Base` subclass in `config/initializers/vite.cr`. `Tag::Base#render` emits raw HTML without escaping:

```crystal
# config/initializers/vite.cr
require "vite"

Vite.configure do |config|
  config.mode = Marten.env.production? ? Vite::Mode::Production : Vite::Mode::Development
  # If using Marten::Middleware::AssetServing (which serves from `assets.root` under `/assets/`),
  # point Vite's `outDir` to `assets/build` and set:
  # config.public_dir = Marten.settings.assets.root
  # config.base_path = Marten.settings.assets.url
  # config.build_dir = "build"
end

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

> **Note:** Unlike Kemal, Marten does not serve `./public` automatically. Serve `public/build` through Nginx/Caddy in production or align `public_dir` / `base_path` with `Marten::Middleware::AssetServing`.

---

## Athena (`Vite::Client` DI)

Instantiate `Vite::Client` directly inside an `@[ADI::Register]` service for dependency injection and isolated parallel tests:

```crystal
require "athena"
require "mime"
require "vite"

@[ADI::Register]
class ViteAssets
  getter client : Vite::Client

  def initialize
    @client = Vite::Client.new do |config|
      config.mode = ENV["ATHENA_ENV"]? == "prod" ? Vite::Mode::Production : Vite::Mode::Development
      config.build_dir = "build"
    end
  end

  delegate tags, asset_path, to: @client
end

@[ADI::Register]
class HomeController < ATH::Controller
  def initialize(@vite : ViteAssets)
  end

  @[ARTA::Get("/")]
  def index : AHTTP::Response
    html = <<-HTML
      <!doctype html>
      <html>
        <head>#{@vite.tags("src/main.ts")}</head>
        <body><div id="app"></div></body>
      </html>
      HTML

    AHTTP::Response.new(
      html,
      headers: HTTP::Headers{"content-type" => MIME.from_extension(".html")}
    )
  end
end

ATH.run
```
