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

  it "proxies Vite HMR WebSockets bidirectionally and negotiates vite-hmr protocol" do
    mock_vite_ws = {% if compare_versions(Crystal::VERSION, "1.20.0") >= 0 %}
                     HTTP::WebSocketHandler.new(subprotocols: ["vite-hmr"]) do |ws, context|
                       ws.send("connected:#{context.request.resource}")
                       ws.on_message { |msg| ws.send("echo:#{msg}") }
                       ws.on_binary { |data| ws.send(data) }
                     end
                   {% else %}
                     HTTP::WebSocketHandler.new do |ws, context|
                       ws.send("connected:#{context.request.resource}")
                       ws.on_message { |msg| ws.send("echo:#{msg}") }
                       ws.on_binary { |data| ws.send(data) }
                     end
                   {% end %}

    with_http_server(mock_vite_ws) do |vite_url|
      client = Vite::Client.new do |config|
        config.mode = Vite::Mode::Development
        config.dev_server_url = vite_url
      end
      proxy = Vite::DevProxy.new(client)

      app_ws = HTTP::WebSocketHandler.new do |ws, context|
        ws.send("app:#{context.request.path}")
      end
      server = HTTP::Server.new([proxy, app_ws]) do |context|
        context.response.print("backend:#{context.request.path}")
      end
      address = server.bind_unused_port("127.0.0.1")
      spawn { server.listen }
      Fiber.yield

      begin
        # 1. Vite HMR WebSocket on root path `/?token=abc` with Sec-WebSocket-Protocol: vite-hmr
        received = Channel(String | Bytes).new(4)
        ws = HTTP::WebSocket.new(
          "127.0.0.1",
          "/?token=abc",
          port: address.port,
          headers: HTTP::Headers{"Sec-WebSocket-Protocol" => "vite-hmr"}
        )
        ws.on_message { |msg| received.send(msg) }
        ws.on_binary { |data| received.send(data) }
        spawn { ws.run }

        received.receive.should eq("connected:/?token=abc")
        ws.send("ping-hmr")
        received.receive.should eq("echo:ping-hmr")
        ws.send(Bytes[1, 2, 3])
        received.receive.should eq(Bytes[1, 2, 3])
        ws.close

        # 2. WebSocket on configured prefix `/@vite/hmr` without subprotocol
        prefix_msg = Channel(String).new(1)
        prefix_ws = HTTP::WebSocket.new("127.0.0.1", "/@vite/hmr", port: address.port)
        prefix_ws.on_message { |msg| prefix_msg.send(msg) }
        spawn { prefix_ws.run }
        prefix_msg.receive.should eq("connected:/@vite/hmr")
        prefix_ws.close

        # 3. Non-Vite app WebSocket passes through to backend handler
        app_msg = Channel(String).new(1)
        chat_ws = HTTP::WebSocket.new("127.0.0.1", "/ws/chat", port: address.port)
        chat_ws.on_message { |msg| app_msg.send(msg) }
        spawn { chat_ws.run }
        app_msg.receive.should eq("app:/ws/chat")
        chat_ws.close
      ensure
        server.close
      end
    end
  end

  it "passes WebSockets through in production and returns 502 when upstream WS is unreachable" do
    prod_client = Vite::Client.new(Vite::Config.new(mode: Vite::Mode::Production))
    prod_proxy = Vite::DevProxy.new(prod_client)
    app_ws = HTTP::WebSocketHandler.new do |ws, context|
      ws.send("app:#{context.request.path}")
    end

    prod_server = HTTP::Server.new([prod_proxy, app_ws])
    prod_addr = prod_server.bind_unused_port("127.0.0.1")
    spawn { prod_server.listen }
    Fiber.yield

    begin
      msg_ch = Channel(String).new(1)
      ws = HTTP::WebSocket.new(
        "127.0.0.1",
        "/?token=prod",
        port: prod_addr.port,
        headers: HTTP::Headers{"Sec-WebSocket-Protocol" => "vite-hmr"}
      )
      ws.on_message { |msg| msg_ch.send(msg) }
      spawn { ws.run }
      msg_ch.receive.should eq("app:/")
      ws.close
    ensure
      prod_server.close
    end

    dev_client = Vite::Client.new do |config|
      config.mode = Vite::Mode::Development
      config.dev_server_url = "http://127.0.0.1:1"
    end
    dev_server = HTTP::Server.new([Vite::DevProxy.new(dev_client)])
    dev_addr = dev_server.bind_unused_port("127.0.0.1")
    spawn { dev_server.listen }
    Fiber.yield

    begin
      res = HTTP::Client.get(
        "http://127.0.0.1:#{dev_addr.port}/?token=fail",
        headers: HTTP::Headers{
          "Connection"             => "Upgrade",
          "Upgrade"                => "websocket",
          "Sec-WebSocket-Version"  => HTTP::WebSocket::Protocol::VERSION,
          "Sec-WebSocket-Key"      => "dGhlIHNhbXBsZSBub25jZQ==",
          "Sec-WebSocket-Protocol" => "vite-hmr",
        }
      )
      res.status_code.should eq(502)
      res.body.should contain("Vite dev server unreachable")
    ensure
      dev_server.close
    end
  end
end
