# frozen_string_literal: true

module Paperwork
  # Thin argv adapter over Production: parse flags, run the workflow, present the
  # Result (human ✓/✗ lines by default, deterministic JSON with --json). No path,
  # artifact, or subprocess logic lives here — that belongs to Production.
  module CLI
    module_function

    USAGE = "usage: paperwork [--json] <spec.json> [out-dir]"

    # @return [Integer] process exit code (0 ok, 1 failure/usage). bin/paperwork exits with it.
    def run(argv, renderer: NodeRenderer.new)
      argv = argv.dup
      json = !argv.delete("--json").nil?

      if argv.empty? || argv[0] == "-h" || argv[0] == "--help"
        warn USAGE
        return argv.empty? ? 1 : 0
      end

      result = Production.run(spec_path: argv[0], out_dir: argv[1], renderer: renderer)
      puts(json ? result.to_json : result.human)
      result.ok ? 0 : 1
    end
  end
end
