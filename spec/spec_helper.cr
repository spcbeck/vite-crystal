require "file_utils"
require "spec"
require "../src/vite"

FIXTURES_DIR = File.expand_path("fixtures", __DIR__)

def fixture_path(name : String) : String
  File.join(FIXTURES_DIR, name)
end

def with_temp_dir(& : String ->)
  dir = File.tempname("vite_spec_")
  Dir.mkdir_p(dir)
  begin
    yield dir
  ensure
    FileUtils.rm_rf(dir)
  end
end

Spec.before_each do
  Vite.reset!
end
