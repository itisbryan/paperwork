# frozen_string_literal: true

require "json"
require "fileutils"

module Paperwork
  # A document-production run reduced to a value: what was produced, which stages
  # ran, and if it failed, where. This is the primary interface — CLI text and
  # --json are both just presentations of one of these.
  #
  #   ok        Boolean — did every stage succeed
  #   spec      String  — absolute path of the input spec
  #   out_dir   String? — absolute output directory (nil if input never resolved)
  #   artifacts Hash    — {html:,pdf:,png:} for files actually written (present ones only)
  #   stages    Array   — [{name:, ok:, ...deterministic stage data}]
  #   error     Hash?   — {stage:, message:} on failure, else nil
  Result = Data.define(:ok, :spec, :out_dir, :artifacts, :stages, :error) do
    def to_h
      { ok:, spec:, out_dir:, artifacts:, stages:, error: }
    end

    def to_json(*)
      JSON.generate(to_h)
    end

    # Human presentation: one ✓/✗ line per stage, plus any input-level error.
    def human
      lines = stages.map { |s| stage_line(s) }
      if error && stages.none? { |s| s[:name] == error[:stage] }
        lines << "✗ #{error[:stage]}: #{error[:message]}"
      end
      lines.join("\n")
    end

    private

    def stage_line(s)
      mark = s[:ok] ? "✓" : "✗"
      case s[:name]
      when "build"
        return "#{mark} build   #{s[:message]}" unless s[:ok]

        kb = (s[:bytes] / 1024.0).round
        "#{mark} build   #{File.basename(artifacts[:html])} " \
          "(#{kb} KB, #{s[:sections]} sections, #{s[:chapters]} chapters)"
      when "render"
        out = [artifacts[:pdf], artifacts[:png]].compact.map { |p| File.basename(p) }.join(", ")
        return "#{mark} render  #{s[:message] || 'failed'}#{out.empty? ? '' : " (kept #{out})"}" unless s[:ok]

        "#{mark} render  #{out} (mermaid #{s[:mermaid_rendered]}/#{s[:mermaid_expected]}, #{s[:errors]} errors)"
      else
        "#{mark} #{s[:name]}  #{s[:message]}"
      end
    end
  end

  # Renderer adapter: HTML file -> PDF + PNG via the Playwright script, returning a
  # structured stage outcome parsed from the script's machine-readable line.
  # Any object with the same #call(html:, pdf:, png:, root:) -> Hash shape can stand
  # in for it (see tests) so the workflow is exercisable without a real browser.
  class NodeRenderer
    MACHINE_PREFIX = "PAPERWORK_RESULT "

    def call(html:, pdf:, png:, root:)
      script = File.join(root, "verify-render.cjs")
      out = IO.popen(["node", script, html, png, pdf], err: %i[child out], &:read)
      status = $?
      data = parse_machine(out)
      return { ok: true, data: data } if status.success?

      { ok: false, data: data.merge(log: out.strip),
        message: "render failed (node exit #{status.exitstatus})" }
    rescue Errno::ENOENT
      { ok: false, data: {}, message: "node not found — install Node.js + run `npm install`" }
    end

    private

    # The script prints deterministic diagnostics as a JSON line; take the last one.
    def parse_machine(out)
      line = out.lines.reverse.find { |l| l.start_with?(MACHINE_PREFIX) }
      return {} unless line

      JSON.parse(line[MACHINE_PREFIX.length..].strip).reject { |k, _| k == "ok" }
           .transform_keys(&:to_sym)
    rescue JSON::ParserError
      {}
    end
  end

  # The deep module: owns the full spec -> {html, pdf, png} workflow. Adapters
  # (Builder for HTML, a renderer for the browser leg) plug in; stage order,
  # artifact naming, directory creation and failure ownership live here.
  module Production
    module_function

    def run(spec_path:, out_dir: nil, renderer: NodeRenderer.new, root: Paperwork.root)
      spec_path = File.expand_path(spec_path)
      unless File.exist?(spec_path)
        return Result.new(ok: false, spec: spec_path, out_dir: nil, artifacts: {}, stages: [],
                          error: { stage: "input", message: "spec not found: #{spec_path}" })
      end

      out_dir = File.expand_path(out_dir || File.dirname(spec_path))
      base = File.basename(spec_path).sub(/\.json\z/i, "")
      paths = { html: "#{base}.html", pdf: "#{base}.pdf", png: "#{base}.png" }
                .transform_values { |f| File.join(out_dir, f) }

      stages = []
      artifacts = {}

      build = build_stage(spec_path, paths[:html], out_dir, root)
      stages << build[:stage]
      unless build[:stage][:ok]
        return Result.new(ok: false, spec: spec_path, out_dir: out_dir, artifacts: artifacts,
                          stages: stages, error: { stage: "build", message: build[:stage][:message] })
      end
      artifacts[:html] = paths[:html]

      r = renderer.call(html: paths[:html], pdf: paths[:pdf], png: paths[:png], root: root)
      stage = { name: "render", ok: r[:ok] }.merge(r[:data] || {})
      stage[:message] = r[:message] if r[:message]
      stages << stage
      artifacts[:pdf] = paths[:pdf] if File.exist?(paths[:pdf])
      artifacts[:png] = paths[:png] if File.exist?(paths[:png])

      error = r[:ok] ? nil : { stage: "render", message: r[:message] || "render failed" }
      Result.new(ok: r[:ok], spec: spec_path, out_dir: out_dir, artifacts: artifacts,
                 stages: stages, error: error)
    end

    # @return [Hash] {stage: {...}} — isolates the HTML build so a spec/parse/IO
    #   failure is owned here, not leaked as a raw backtrace.
    def build_stage(spec_path, html_path, out_dir, root)
      FileUtils.mkdir_p(out_dir)
      mermaid = File.join(root, "assets", "mermaid.min.js")
      builder = Builder.from_files(spec_path, mermaid)
      doc = builder.to_html
      File.write(html_path, doc)
      st = builder.stats(doc)
      { stage: { name: "build", ok: true, bytes: st[:bytes], sections: st[:sections], chapters: st[:chapters] } }
    rescue StandardError => e
      { stage: { name: "build", ok: false, message: e.message } }
    end
  end
end
