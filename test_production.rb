# frozen_string_literal: true

# Workflow-contract tests for the Production seam + thin CLI. A fake renderer
# stands in for Playwright, so the whole spec -> Result path runs with no browser.
# Run: ruby test_production.rb
$LOAD_PATH.unshift File.expand_path("lib", __dir__)
require "paperwork"
require "tmpdir"
require "json"
require "stringio"

# Renderer double: same #call shape as NodeRenderer. Optionally writes the pdf/png
# so artifact detection has real files to find.
FakeRenderer = Struct.new(:ok, :data, :message, :make_files, keyword_init: true) do
  def call(html:, pdf:, png:, root:)
    if make_files
      File.write(pdf, "%PDF-fake")
      File.write(png, "PNG-fake")
    end
    ok ? { ok: true, data: data || {} } : { ok: false, data: data || {}, message: message }
  end
end

SPEC = { "title" => "T", "sections" => [{ "heading" => "1. A", "text" => "hello" }] }.freeze

def with_spec(contents = JSON.generate(SPEC))
  Dir.mktmpdir do |dir|
    spec = File.join(dir, "doc.json")
    File.write(spec, contents)
    yield spec, dir
  end
end

def capture_stdout
  old = $stdout
  $stdout = StringIO.new
  code = yield
  [code, $stdout.string]
ensure
  $stdout = old
end

def assert(cond, msg) = cond || raise("FAIL: #{msg}")

ok_render = FakeRenderer.new(
  ok: true, make_files: true,
  data: { mermaid_expected: 0, mermaid_rendered: 0, errors: 0, tables: 0, code_blocks: 0 }
)

# --- success: both stages, all artifacts, machine-readable result ---------------
with_spec do |spec, _dir|
  r = Paperwork::Production.run(spec_path: spec, renderer: ok_render)
  assert r.ok, "success result ok"
  assert r.stages.map { |s| s[:name] } == %w[build render], "stage order build,render"
  assert r.artifacts.keys.sort == %i[html pdf png], "all three artifacts: #{r.artifacts.keys}"
  assert File.exist?(r.artifacts[:html]), "html actually written"
  assert r.error.nil?, "no error on success"
  build = r.stages.first
  assert build[:sections] == 1 && build[:chapters] == 1, "build stats: #{build.inspect}"
  assert build[:bytes].positive?, "build reports bytes"

  # machine surface round-trips
  j = JSON.parse(r.to_json)
  assert j["ok"] == true, "json ok"
  assert j["artifacts"].key?("pdf"), "json artifacts include pdf"
  assert j["stages"][1]["name"] == "render", "json render stage"
  assert r.human.include?("✓ build"), "human has build line"
  assert r.human.include?("✓ render"), "human has render line"
end

# --- render failure: html kept, no pdf/png, error owned by render ---------------
with_spec do |spec, _dir|
  bad = FakeRenderer.new(ok: false, message: "mermaid syntax error", make_files: false)
  r = Paperwork::Production.run(spec_path: spec, renderer: bad)
  assert !r.ok, "render failure not ok"
  assert r.error == { stage: "render", message: "mermaid syntax error" }, "error owned by render: #{r.error.inspect}"
  assert r.artifacts.keys == [:html], "only html survived: #{r.artifacts.keys}"
  assert r.stages.last[:ok] == false, "render stage marked failed"
  assert r.human.include?("✗ render"), "human shows failed render"
end

# --- missing spec: input error, no stages ---------------------------------------
r = Paperwork::Production.run(spec_path: "/no/such/spec.json", renderer: ok_render)
assert !r.ok, "missing spec not ok"
assert r.error[:stage] == "input", "missing spec is input error"
assert r.stages.empty?, "no stages ran"
assert r.human.include?("✗ input"), "human shows input error"

# --- malformed spec: build stage fails, no artifacts ----------------------------
with_spec("{ not json") do |spec, _dir|
  r = Paperwork::Production.run(spec_path: spec, renderer: ok_render)
  assert !r.ok, "bad json not ok"
  assert r.error[:stage] == "build", "bad json owned by build"
  assert r.artifacts.empty?, "no artifacts when build fails"
end

# --- CLI: default human, --json, exit codes, usage ------------------------------
with_spec do |spec, dir|
  code, out = capture_stdout { Paperwork::CLI.run([spec, dir], renderer: ok_render) }
  assert code.zero?, "cli success exit 0"
  assert out.include?("✓ render"), "cli human output"

  code, out = capture_stdout { Paperwork::CLI.run(["--json", spec, dir], renderer: ok_render) }
  assert code.zero?, "cli json exit 0"
  j = JSON.parse(out)
  assert j["ok"] && j["artifacts"].key?("html"), "cli --json emits result"
  assert out.lines.size == 1, "json is a single line"

  bad = FakeRenderer.new(ok: false, message: "boom", make_files: false)
  code, = capture_stdout { Paperwork::CLI.run([spec, dir], renderer: bad) }
  assert code == 1, "cli failure exit 1"
end

assert Paperwork::CLI.run([]) == 1, "no args -> exit 1"
assert Paperwork::CLI.run(["-h"]) == 0, "help -> exit 0"

# --- NodeRenderer parses the verify-render.cjs machine line (their shared contract) ---
parsed = Paperwork::NodeRenderer.new.send(
  :parse_machine,
  %(mermaid SVGs rendered: 3\nPAPERWORK_RESULT {"ok":true,"mermaid_expected":3,"mermaid_rendered":3,"tables":5}\n)
)
assert parsed == { mermaid_expected: 3, mermaid_rendered: 3, tables: 5 },
       "parse_machine drops ok + symbolizes keys: #{parsed.inspect}"
assert Paperwork::NodeRenderer.new.send(:parse_machine, "no machine line here").empty?,
       "parse_machine tolerates missing line"

# --- drift guard: verify-render.cjs must emit every field human() reads ----------
# human()'s render line prints mermaid_rendered/mermaid_expected/errors; if the JS
# stops emitting one they'd silently render as nil. Grep the source, no browser.
cjs = File.read(File.expand_path("verify-render.cjs", __dir__))
result_block = cjs[/PAPERWORK_RESULT.*?\}\)\)/m] or raise "FAIL: no PAPERWORK_RESULT in verify-render.cjs"
%w[mermaid_rendered mermaid_expected errors].each do |k|
  assert result_block.include?(k), "verify-render.cjs PAPERWORK_RESULT missing #{k} (human() reads it)"
end

puts "ok — all production/CLI workflow checks passed"
