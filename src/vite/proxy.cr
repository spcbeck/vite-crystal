require "http/client"
require "http/server"
require "uri"
require "../vite"

module Vite
  # Optional `HTTP::Handler` that proxies Vite dev-server asset requests from your
  # Crystal backend to the running Vite dev server in development mode.
  #
  # Require `"vite/proxy"` explicitly to opt in without adding HTTP server/client
  # dependencies to the core shard entrypoint.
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

    DEFAULT_PATHS = ["/@vite/", "/@react-refresh", "/@fs/", "/@id/", "/node_modules/"]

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
      unless @client.dev? && proxy_path?(context.request.path)
        call_next(context)
        return
      end

      forward_request(context)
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
      context.response.status_code = 502
      context.response.content_type = "text/plain; charset=utf-8"
      context.response.print("Vite dev server unreachable at #{@client.dev_server_url}")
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
