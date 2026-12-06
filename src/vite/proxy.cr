require "http/client"
require "http/server"
require "http/web_socket"
require "uri"
require "../vite"

module Vite
  # Optional `HTTP::Handler` that proxies Vite dev-server HTTP asset requests and
  # WebSocket HMR connections (`Sec-WebSocket-Protocol: vite-hmr`) through your
  # Crystal backend in development mode.
  #
  # Require `"vite/proxy"` explicitly to opt in without adding HTTP server, client,
  # or WebSocket dependencies to the core `require "vite"` entrypoint.
  #
  # ## Example
  #
  # ```
  # require "http/server"
  # require "vite"
  # require "vite/proxy"
  #
  # server = HTTP::Server.new([Vite::DevProxy.new]) do |context|
  #   context.response.print(Vite.tags("src/main.ts"))
  # end
  # ```
  class DevProxy
    include HTTP::Handler

    DEFAULT_PATHS     = ["/@vite/", "/@react-refresh", "/@fs/", "/@id/", "/node_modules/"]
    VITE_HMR_PROTOCOL = "vite-hmr"

    private HOP_BY_HOP_HEADERS = Set{
      "connection",
      "keep-alive",
      "proxy-authenticate",
      "proxy-authorization",
      "te",
      "trailers",
      "transfer-encoding",
      "upgrade",
      "host",
    }

    private WS_HANDSHAKE_HEADERS = Set{
      "sec-websocket-key",
      "sec-websocket-version",
      "sec-websocket-extensions",
      "sec-websocket-accept",
      "sec-websocket-protocol",
    }

    @client : Client
    @prefixes : Array(String)

    def initialize(@client : Client = Vite.client, paths : Enumerable(String) = DEFAULT_PATHS)
      base = @client.config.normalized_base_path
      @prefixes = paths.map do |path|
        clean = path.lstrip('/')
        base.empty? ? "/#{clean}" : "/#{base}/#{clean}"
      end
    end

    def call(context : HTTP::Server::Context) : Nil
      unless @client.dev?
        call_next(context)
        return
      end

      request = context.request
      if websocket_upgrade_request?(request)
        handle_websocket(context)
      elsif proxy_path?(request.path)
        forward_request(context)
      else
        call_next(context)
      end
    end

    private def handle_websocket(context : HTTP::Server::Context) : Nil
      request = context.request
      unless vite_hmr_protocol?(request) || proxy_path?(request.path)
        call_next(context)
        return
      end

      forward_websocket(context)
    end

    private def proxy_path?(request_path : String) : Bool
      @prefixes.any? do |prefix|
        if prefix.ends_with?('/')
          request_path.starts_with?(prefix)
        else
          request_path == prefix || request_path.starts_with?("#{prefix}/")
        end
      end
    end

    private def websocket_upgrade_request?(request : HTTP::Request) : Bool
      return false unless upgrade = request.headers["Upgrade"]?
      return false unless upgrade.compare("websocket", case_insensitive: true) == 0

      request.headers.includes_word?("Connection", "Upgrade")
    end

    private def vite_hmr_protocol?(request : HTTP::Request) : Bool
      return false unless header = request.headers["Sec-WebSocket-Protocol"]?
      header.split(',').any? { |token| token.strip == VITE_HMR_PROTOCOL }
    end

    private def requested_protocols(request : HTTP::Request) : Array(String)?
      return unless header = request.headers["Sec-WebSocket-Protocol"]?
      protocols = header.split(',').map(&.strip).reject(&.empty?)
      protocols.empty? ? nil : protocols
    end

    private def forward_request(context : HTTP::Server::Context) : Nil
      dev_origin = @client.dev_server_url
      uri = URI.parse(dev_origin)

      HTTP::Client.new(uri) do |upstream|
        upstream.compress = false
        req_headers = copy_filtered_headers(context.request.headers)
        upstream.exec(
          context.request.method,
          context.request.resource,
          headers: req_headers,
          body: context.request.body
        ) do |res|
          context.response.status_code = res.status_code
          copy_filtered_headers(res.headers, context.response.headers)
          IO.copy(res.body_io, context.response)
        end
      end
    rescue IO::Error | Socket::ConnectError
      respond_unreachable(context)
    end

    private def forward_websocket(context : HTTP::Server::Context) : Nil
      key = validate_ws_handshake(context)
      return unless key

      connection = connect_upstream_websocket(context)
      return unless connection

      upstream, accepted_protocol = connection
      complete_ws_upgrade(context, key, upstream, accepted_protocol)
    end

    private def validate_ws_handshake(context : HTTP::Server::Context) : String?
      request = context.request
      response = context.response

      if request.method != "GET" || request.version != "HTTP/1.1" || !request.headers.has_key?("Host")
        response.respond_with_status(:bad_request)
        return
      end

      version = request.headers["Sec-WebSocket-Version"]?
      unless version == HTTP::WebSocket::Protocol::VERSION
        response.status = :upgrade_required
        response.headers["Sec-WebSocket-Version"] = HTTP::WebSocket::Protocol::VERSION
        return
      end

      key = request.headers["Sec-WebSocket-Key"]?
      unless key
        response.respond_with_status(:bad_request)
        return
      end

      key
    end

    private def connect_upstream_websocket(context : HTTP::Server::Context) : {HTTP::WebSocket, String?}?
      uri = URI.parse(@client.dev_server_url)
      host = uri.hostname
      unless host
        respond_unreachable(context)
        return
      end

      tls = uri.scheme.in?("https", "wss")
      headers = copy_ws_request_headers(context.request.headers)
      protocols = requested_protocols(context.request)
      {% if compare_versions(Crystal::VERSION, "1.20.0") >= 0 %}
        protocol = HTTP::WebSocket::Protocol.new(
          host,
          context.request.resource,
          uri.port,
          tls,
          headers,
          protocols: protocols
        )
        {HTTP::WebSocket.new(protocol), protocol.protocol}
      {% else %}
        headers["Sec-WebSocket-Protocol"] = protocols.join(",") if protocols
        protocol = HTTP::WebSocket::Protocol.new(
          host,
          context.request.resource,
          uri.port,
          tls,
          headers
        )
        {HTTP::WebSocket.new(protocol), protocols.try(&.first?)}
      {% end %}
    rescue IO::Error | Socket::Error
      respond_unreachable(context)
      nil
    end

    private def complete_ws_upgrade(
      context : HTTP::Server::Context,
      key : String,
      upstream : HTTP::WebSocket,
      accepted_protocol : String?,
    ) : Nil
      response = context.response
      response.status = :switching_protocols
      response.headers["Upgrade"] = "websocket"
      response.headers["Connection"] = "Upgrade"
      response.headers["Sec-WebSocket-Accept"] = HTTP::WebSocket::Protocol.key_challenge(key)
      response.headers["Sec-WebSocket-Protocol"] = accepted_protocol if accepted_protocol

      response.upgrade do |io|
        downstream = HTTP::WebSocket.new(io, sync_close: false)
        bridge_websockets(downstream, upstream)
      end
    end

    private def bridge_websockets(downstream : HTTP::WebSocket, upstream : HTTP::WebSocket) : Nil
      wire_forwarding(downstream, upstream)
      wire_forwarding(upstream, downstream)

      done = Channel(Nil).new(1)
      spawn do
        upstream.run
      ensure
        safe_close(downstream)
        done.send(nil)
      end

      begin
        downstream.run
      ensure
        safe_close(upstream)
        done.receive
      end
    end

    private def wire_forwarding(source : HTTP::WebSocket, target : HTTP::WebSocket) : Nil
      source.on_message { |msg| safe_send(target, msg) }
      source.on_binary { |data| safe_send(target, data) }
      source.on_ping { |msg| safe_ping(target, msg) }
      source.on_pong { |msg| safe_pong(target, msg) }
      source.on_close { |code, msg| safe_close(target, code, msg) }
    end

    private def safe_send(target : HTTP::WebSocket, payload : String | Bytes) : Nil
      return if target.closed?
      target.send(payload)
    rescue IO::Error
      nil
    end

    private def safe_ping(target : HTTP::WebSocket, message : String) : Nil
      return if target.closed?
      target.ping(message)
    rescue IO::Error
      nil
    end

    private def safe_pong(target : HTTP::WebSocket, message : String) : Nil
      return if target.closed?
      target.pong(message)
    rescue IO::Error
      nil
    end

    private def safe_close(target : HTTP::WebSocket) : Nil
      return if target.closed?
      target.close
    rescue IO::Error
      nil
    end

    private def safe_close(
      target : HTTP::WebSocket,
      code : HTTP::WebSocket::CloseCode,
      message : String,
    ) : Nil
      return if target.closed?
      if code.abnormal_closure? || code.no_status_received?
        target.close
      else
        target.close(code, message)
      end
    rescue IO::Error
      nil
    end

    private def respond_unreachable(context : HTTP::Server::Context) : Nil
      context.response.status_code = 502
      context.response.content_type = "text/plain; charset=utf-8"
      context.response.print("Vite dev server unreachable at #{@client.dev_server_url}")
    end

    private def copy_ws_request_headers(source : HTTP::Headers) : HTTP::Headers
      target = HTTP::Headers.new
      source.each do |key, values|
        lower = key.downcase
        next if HOP_BY_HOP_HEADERS.includes?(lower) || WS_HANDSHAKE_HEADERS.includes?(lower)
        values.each { |value| target.add(key, value) }
      end
      target
    end

    private def copy_filtered_headers(source : HTTP::Headers, target : HTTP::Headers = HTTP::Headers.new) : HTTP::Headers
      source.each do |key, values|
        next if HOP_BY_HOP_HEADERS.includes?(key.downcase)
        values.each { |value| target.add(key, value) }
      end
      target
    end
  end
end
