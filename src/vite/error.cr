module Vite
  # Base error class for all `Vite` errors.
  class Error < Exception
  end

  # Base error for problems loading or validating a Vite manifest.
  class ManifestError < Error
  end

  # Raised when the configured Vite manifest file cannot be found on disk.
  class ManifestNotFoundError < ManifestError
    # Filesystem path that was checked.
    getter path : String

    def initialize(@path : String)
      super("Vite manifest not found at #{@path.inspect}")
    end
  end

  # Raised when a Vite manifest contains invalid JSON or broken chunk references.
  class ManifestParseError < ManifestError
    # Source label or file path where the invalid manifest originated.
    getter source : String

    def initialize(message : String, @source : String = "<string>")
      super("Invalid Vite manifest at #{@source}: #{message}")
    end
  end

  # Raised when a requested entrypoint or asset key is absent from the manifest.
  class EntryNotFoundError < Error
    # Entrypoint key that failed to resolve.
    getter entry : String

    # List of available keys present in the manifest.
    getter available_entries : Array(String)

    def initialize(@entry : String, @available_entries : Array(String))
      listing = @available_entries.empty? ? "(none)" : @available_entries.join(", ")
      super("Entry #{@entry.inspect} not found in Vite manifest. Available entries: #{listing}")
    end
  end
end
