require "../spec_helper"

{% if compare_versions(Crystal::VERSION, "1.21.0") >= 0 %}
  describe "Concurrency safety under Fiber::ExecutionContext::Parallel" do
    it "handles concurrent cold-start reads and reloads without races or corruption" do
      with_temp_dir do |dir|
        manifest_file = File.join(dir, "manifest.json")
        File.write(manifest_file, <<-JSON)
          {
            "src/main.ts": {
              "file": "assets/main-v1.js",
              "isEntry": true,
              "css": ["assets/main-v1.css"]
            }
          }
          JSON

        client = Vite::Client.new do |config|
          config.mode = Vite::Mode::Production
          config.manifest_path = manifest_file
        end

        ctx = Fiber::ExecutionContext::Parallel.new("vite-spec-readers", maximum: 4)
        reader_count = 16
        iterations = 40
        done = Channel(String?).new(reader_count)

        reader_count.times do
          ctx.spawn do
            error : String? = nil
            iterations.times do
              path = client.asset_path("src/main.ts")
              tags = client.tags("src/main.ts")
              unless path.in?(["/build/assets/main-v1.js", "/build/assets/main-v2.js"])
                error = "unexpected asset_path: #{path}"
                break
              end
              unless tags.includes?("assets/main-v1.") || tags.includes?("assets/main-v2.")
                error = "unexpected tags: #{tags}"
                break
              end
              Fiber.yield
            end
            done.send(error)
          rescue ex
            done.send("#{ex.class}: #{ex.message}")
          end
        end

        File.write(manifest_file, <<-JSON)
          {
            "src/main.ts": {
              "file": "assets/main-v2.js",
              "isEntry": true,
              "css": ["assets/main-v2.css"]
            }
          }
          JSON

        4.times do
          client.reload!
          Fiber.yield
        end

        reader_count.times do
          done.receive.should be_nil
        end

        client.asset_path("src/main.ts").should eq("/build/assets/main-v2.js")
      end
    end

    it "safely initializes and configures the global Vite module client across fibers" do
      ctx = Fiber::ExecutionContext::Parallel.new("vite-spec-global", maximum: 4)
      workers = 8
      done = Channel(String?).new(workers)

      workers.times do |idx|
        ctx.spawn do
          if idx.even?
            Vite.configure do |config|
              config.mode = Vite::Mode::Production
              config.manifest_path = fixture_path("vite8_manifest.json")
            end
          end
          path = Vite.asset_path("src/main.tsx")
          done.send(path == "/build/assets/main-BRBmoGS9.js" ? nil : "bad path: #{path}")
        rescue Vite::ManifestNotFoundError
          # Before configure completes in parallel, default client points to public/build/.vite/manifest.json
          done.send(nil)
        rescue ex
          done.send("#{ex.class}: #{ex.message}")
        end
      end

      workers.times do
        done.receive.should be_nil
      end
    end
  end
{% end %}
