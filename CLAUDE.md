# CLAUDE.md

Guide for Claude Code working in **paperwork**. User-facing usage lives in `README.md`; this file is the internal map + the gotchas that bite.

## What it is

A Ruby CLI that renders a `spec.json` (any structured document: API guides, SOPs, manuals, reports) into a polished single-file **HTML**, then produces a **PDF + screenshot**. API-flavored features (endpoint cards, method pills, status badges) are content-driven and dormant unless the content triggers them. One data flow, two languages:

```
spec.json ──Paperwork::Builder (Ruby)──▶ out.html ──verify-render.cjs (Playwright)──▶ out.pdf + out.png
```

Ruby owns all templating/formatting. Node owns *only* the browser render, because Mermaid diagrams are JS and PDF pagination is the browser's print engine — nothing in Ruby can do that leg.

**The workflow seam.** `Paperwork::Production` is the deep module that owns the whole run: artifact naming, `mkdir`, stage order (build → render), and failure ownership. It returns a `Paperwork::Result` value object — the first-class, machine-readable surface. `Builder` and the renderer are adapters *behind* it; `CLI` is a thin argv adapter *in front* of it. Add workflow behavior (a new stage, artifact policy, retry) to `Production`, never to `CLI` or `Builder`.

```
CLI (argv, --json)  ─▶  Production.run  ─▶  Result {ok, artifacts, stages, error}
                          ├─ Builder#to_html      (adapter: spec → HTML)
                          └─ NodeRenderer#call     (adapter: HTML → PDF+PNG, swappable)
```

## Files

| Path | Role |
|------|------|
| `bin/paperwork` | CLI entry — `$LOAD_PATH.unshift lib` then `Paperwork::CLI.run(ARGV)` |
| `lib/paperwork.rb` | Loader: `VERSION` + requires the two files below |
| `lib/paperwork/builder.rb` | `Paperwork::Builder` core — state, constants (`STRINGS`, `EN_TERMS`), `from_files`, `write` |
| `lib/paperwork/builder/formatting.rb` | Reopened `Builder` — inline text formatting + syntax highlighting |
| `lib/paperwork/builder/renderers.rb` | Reopened `Builder` — section classification + per-section renderers |
| `lib/paperwork/builder/template.rb` | Reopened `Builder` — TOC + page template (the CSS heredoc lives here) |
| `lib/paperwork/production.rb` | `Paperwork::Production` (workflow), `Paperwork::Result` (machine-readable value), `Paperwork::NodeRenderer` (Playwright adapter) |
| `lib/paperwork/cli.rb` | `Paperwork::CLI` — argv/flags → `Production.run` → present `Result` (human or `--json`) |
| `test_builder.rb` | In-memory structural checks — `ruby test_builder.rb` |
| `test_production.rb` | Workflow/CLI contract via a fake renderer (no Playwright) — `ruby test_production.rb` |
| `verify-render.cjs` | Playwright: HTML→PDF+PNG; asserts every `.mermaid` block produced an `<svg>`, exits non-zero otherwise |
| `assets/mermaid.min.js` | Vendored Mermaid, inlined into the HTML `<script>` — offline, no CDN |
| `paperwork.gemspec` / `Gemfile` | Ruby packaging |
| `package.json` | Node side — the single `playwright` dep for the render step |

## Run & test

```bash
bundle install && npm install               # npm postinstall pulls Chromium
bin/paperwork spec.json [out-dir]           # full run; human ✓/✗ per stage
bin/paperwork --json spec.json [out-dir]    # same run, one-line JSON Result (for agents)
```

The CLI exits `0` only if every stage succeeded, `1` otherwise (`bin/paperwork` does `exit CLI.run(...)`). `CLI.run`/`Production.run` never call `abort`/`exit` — they return a value — so they're callable in-process.

HTML-only (no Node/Chromium needed — fast inner loop when changing the builder):

```ruby
require "paperwork"
Paperwork::Builder.from_files("spec.json", "assets/mermaid.min.js").write("out.html")
```

Run `ruby test_builder.rb` (builder/HTML structure) and `ruby test_production.rb` (workflow + CLI, via a fake renderer) after changes — both are pure Ruby, no Node/Chromium. For bigger changes also rebuild a known spec and diff structural counts against the prior HTML; the reference spec is `sap-api-guide-vi.json` in the WMS repo.

## Conventions & gotchas

- **The naming chain is fixed:** gem `paperwork` → `require "paperwork"` → `module Paperwork`. Rename one, rename all three, or `gem install` breaks.
- **`Builder` is pure stdlib** (`json`, `fileutils`). Keep it that way — the whole point is that the HTML leg has zero runtime deps. New deps belong on the Node side if at all.
- **Regex ports from the original JS:** the JSON/bash syntax highlighters (`hl_json`/`hl_bash`) are single-pass `gsub` with alternation, branching on *which* capture group matched via `$~[n]` (mirrors JS's `undefined` group checks). Don't "simplify" into multiple passes — nesting would double-wrap spans.
- **`^` in Ruby regex is multiline by default** (unlike JS). In `hl_bash` this is intentional (a flag after a newline still highlights). Don't add `\A` thinking it's a bug.
- **Spec keys are strings** (`JSON.parse`, no symbolize) — always `s["heading"]`, never `s[:heading]`.
- **Section detection is content-driven, not flagged:** text starting `Method:` → endpoint card; heading prefix `Phần ` → divider page; `Lưu ý/Ghi chú/Khuyến nghị/Cảnh báo` → callout. See `render_section`. The detection vocabulary lives in `Builder::STRINGS` (Vietnamese defaults, backward compatible). Per-spec: `"locale": "en"` picks the neutral English preset (`STRINGS_EN`: `Note:/Warning:/Tip:/Danger:` callouts, `Part` dividers, `Path:` endpoint keys, no branding), `"locale": {...}` overrides any subset, `{"preset": "en", ...}` combines both.
- **Images degrade gracefully:** an `image.src` pointing at a missing file renders a labelled placeholder slot, not an error. Drop the PNG at that path and rebuild to fill it — no spec edit.
- **Bold-term whitelist:** `EN_TERMS` is the Vietnamese-tuned default; override per-spec with `"boldTerms": [...]` (entries are regex alternatives), or `[]` to disable.
- **`Builder.new` takes data, not paths** — parsed spec `Hash` + mermaid `String` (+ `spec_dir:` for image lookups). `Builder.from_files` is the path-reading adapter the CLI uses.
- **Don't hand-edit generated `.html`/`.pdf`/`.png`** — regenerate from the spec.
- **The PDF page-footer** is passed from build to render via `<meta name="doc-footer">` and `<meta name="doc-page-word">` tags in the HTML `<head>` — `verify-render.cjs` reads them back, since it never sees the spec.
- **`Result` is the surface, text is a view of it.** Add machine data to `Result`/stages; `human` and `--json` both derive from it. Don't `puts` from `Production`/`Builder#to_html` — presentation is the CLI's job.
- **Renderer is swappable.** Anything with `#call(html:, pdf:, png:, root:)` returning `{ok:, data:, message:}` can replace `NodeRenderer` (tests do this to skip Playwright). `Production.run(..., renderer:)` and `CLI.run(argv, renderer:)` both accept it.
- **Ruby↔Node contract:** `verify-render.cjs` prints one `PAPERWORK_RESULT {json}` line; `NodeRenderer#parse_machine` reads the last such line and drops `ok` (exit status is the source of truth for success). Keep the field names in sync across both files. Keep this line deterministic — no timings.

## Change ONLY what's asked

Match the surrounding style; the CSS is a single large heredoc in `build` — keep it inline, don't extract to a separate stylesheet unless asked.
