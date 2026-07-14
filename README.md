# paperwork

Ruby CLI that turns a `spec.json` into a polished **HTML + PDF** document — API guides,
SOPs, manuals, reports (auto TOC, cover page, callouts, tables, Mermaid diagrams; plus
content-driven endpoint cards, HTTP method pills, and status badges when the doc needs them).

The document is built in Ruby (`lib/paperwork.rb`); the final PDF + screenshot are
rendered by shelling out to a small Playwright script (`verify-render.cjs`), because
Mermaid and PDF pagination need a real headless browser.

## Install

```bash
bundle install                 # or: gem build paperwork.gemspec && gem install ./paperwork-*.gem
npm install                    # render step: installs playwright + chromium (postinstall)
```

Ruby ≥ 3.0, Node (for the render step only), and Chromium (auto-installed by `npm install`).

## Use

```bash
bin/paperwork path/to/spec.json          # writes spec.html / spec.pdf / spec.png beside it
bin/paperwork spec.json out/             # or into out/
```

Installed as a gem, the `paperwork` command is on your PATH:

```bash
paperwork spec.json
```

Only need the HTML (no Node/Chromium)? The builder stands alone:

```ruby
require "paperwork"
Paperwork::Builder.from_files("spec.json", "assets/mermaid.min.js").write("out.html")
```

## Spec format

Only these top-level fields are read; everything else is per-section content.

| field         | purpose                                             |
|---------------|-----------------------------------------------------|
| `title`       | cover + document title                              |
| `subtitle`    | cover subtitle (optional)                           |
| `tag`         | small pill on cover (default `"Internal"`)          |
| `footer`      | cover + PDF page footer                             |
| `accentColor` | hex accent, default `#0a6ed1`                        |
| `meta`        | `{ label: value }` rows shown on the cover          |
| `sections`    | array of content sections (see below)               |

**Section conventions** (auto-detected, no flags needed):
- text starting with `Method:` → endpoint card with an HTTP method pill
- heading starting with `Phần ` → role-group divider page
- heading starting with `Lưu ý / Ghi chú / Khuyến nghị / Cảnh báo` → callout box
- `section.image: { src, caption }` → figure; omit `src` (or point at a missing file) for a placeholder slot
- `section.mermaid: "..."` → diagram rendered to SVG
- `section.table: { columns, rows, widths }` → styled table (3-digit cells → status badges)
- each top-level `N.` section starts on a new printed page

Copy `docs/integrations/sap-api-guide-vi.json` from the WMS repo as a working template.

## Layout

- `bin/paperwork` — CLI entry point
- `lib/paperwork.rb` — `Builder` (spec → HTML) + `CLI` (build, then shell to render)
- `verify-render.cjs` — Playwright: HTML → PDF + screenshot, asserts every Mermaid block rendered
- `assets/mermaid.min.js` — vendored, offline

## Notes

- `Paperwork::Builder` is pure Ruby (stdlib only). Node/Playwright is used *only* for the PDF step.
- The bold-term whitelist (`EN_TERMS` in `lib/paperwork.rb`) is tuned for Vietnamese API
  docs; edit it or empty it for other languages.
