require "../spec_helper"
require "../../src/vite/proxy"

private def with_http_server(handler : HTTP::Handler | HTTP::Handler::HandlerProc, &)
  server = HTTP::Server.new(handler)
  address = server.bind_unused_port("127.0.0.1")
  spawn { server.listen }
  Fiber.yield
  begin
    yield "http://127.0.0.1:#{address.port}"
  ensure
    server.close
  end
end

describe Vite::DevProxy do
  it "passes through requests unchanged when not in dev mode" do
    client = Vite::Client.new(Vite::Config.new(mode: Vite::Mode::Production))
    proxy = Vite::DevProxy.new(client)

    server = HTTP::Server.new([proxy]) do |context|
      context.response.print("backend:#{context.request.path}")
    end
    address = server.bind_unused_port("127.0.0.1")
    spawn { server.listen }
    Fiber.yield

    begin
      res = HTTP::Client.get("http://127.0.0.1:#{address.port}/@vite/client")
      res.status_code.should eq(200)
      res.body.should eq("backend:/@vite/client")
    ensure
      server.close
    end
  end

  it "proxies matching dev-server paths and forwards status, headers, and query params" do
    mock_vite = ->(context : HTTP::Server::Context) do
      context.response.status_code = 200
      context.response.content_type = "application/javascript"
      context.response.headers["X-Upstream"] = "vite-dev"
      context.response.print("vite:#{context.request.resource}:#{context.request.headers["X-Test"]?}")
    end

    with_http_server(mock_vite) do |vite_url|
      client = Vite::Client.new do |config|
        config.mode = Vite::Mode::Development
        config.dev_server_url = vite_url
      end
      proxy = Vite::DevProxy.new(client, paths: Vite::DevProxy::DEFAULT_PATHS + ["/src/"])

      server = HTTP::Server.new([proxy]) do |context|
        context.response.print("backend:#{context.request.path}")
      end
      address = server.bind_unused_port("127.0.0.1")
      spawn { server.listen }
      Fiber.yield

      begin
        proxied = HTTP::Client.get(
          "http://127.0.0.1:#{address.port}/@vite/client?t=123",
          headers: HTTP::Headers{"X-Test" => "ok"}
        )
        proxied.status_code.should eq(200)
        proxied.headers["X-Upstream"].should eq("vite-dev")
        proxied.body.should eq("vite:/@vite/client?t=123:ok")

        src_res = HTTP::Client.get("http://127.0.0.1:#{address.port}/src/main.ts")
        src_res.status_code.should eq(200)
        src_res.body.should eq("vite:/src/main.ts:")

        app_res = HTTP::Client.get("http://127.0.0.1:#{address.port}/src-other")
        app_res.body.should eq("backend:/src-other")
      ensure
        server.close
      end
    end
  end

  it "respects config.base_path and returns 502 when dev server is unreachable" do
    client = Vite::Client.new do |config|
      config.mode = Vite::Mode::Development
      config.dev_server_url = "http://127.0.0.1:1"
      config.base_path = "/app/"
    end
    proxy = Vite::DevProxy.new(client)

    server = HTTP::Server.new([proxy]) do |context|
      context.response.print("backend:#{context.request.path}")
    end
    address = server.bind_unused_port("127.0.0.1")
    spawn { server.listen }
    Fiber.yield

    begin
      res = HTTP::Client.get("http://127.0.0.1:#{address.port}/app/@vite/client")
      res.status_code.should eq(502)
      res.body.should contain("Vite dev server unreachable")

      passthrough = HTTP::Client.get("http://127.0.0.1:#{address.port}/@vite/client")
      passthrough.status_code.should eq(200)
      passthrough.body.should eq("backend:/@vite/client")
    ensure
      server.close
    end
  end
end
