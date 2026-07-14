# frozen_string_literal: true

# Minimal structural checks on Builder: spec Hash in -> HTML String out, no disk.
# Run: ruby test_builder.rb
$LOAD_PATH.unshift File.expand_path("lib", __dir__)
require "paperwork"

def build(spec) = Paperwork::Builder.new(spec, "/*mermaid*/").send(:build)

# --- default (Vietnamese) locale: content-driven detection --------------------
html = build(
  "title" => "T",
  "sections" => [
    { "heading" => "Phần I — Nhóm", "text" => "d" },
    { "heading" => "1. Chương", "text" => "Method: POST\nĐường dẫn: /api/x\n\nbody" },
    { "heading" => "Lưu ý: cẩn thận", "text" => "c" },
    { "heading" => "2. Bảng", "table" => { "columns" => %w[a b], "rows" => [%w[POST ok]] },
      "code" => '{"a":1}' }
  ]
)
raise "endpoint card" unless html.include?('class="endpoint"')
raise "path"          unless html.include?("/api/x")
raise "callout"       unless html.include?('class="callout c-warn"')
raise "callout strip" unless html.include?('c-title">cẩn thận')
raise "part divider"  unless html.include?('id="part-I"')
raise "toc chapters"  unless html.scan('class="toc-chap"').length == 2
raise "codeblock"     unless html.include?('class="codeblock"')
raise "method pill"   unless html.include?('class="method m-POST"')
raise "page word"     unless html.include?('name="doc-page-word" content="Trang"')
raise "lang"          unless html.include?('<html lang="vi">')
raise "no branding in defaults" if html.include?("Nanoco")

# --- spec-level locale override ------------------------------------------------
html = build(
  "title" => "T",
  "locale" => {
    "lang" => "en", "toc" => "Contents", "part" => "Part", "page" => "Page",
    "callouts" => { "note" => ["c-info", "Note"] },
    "endpoint_keys" => %w[Method Path Auth], "path_keys" => ["Path"]
  },
  "sections" => [
    { "heading" => "Part I — Group", "text" => "d" },
    { "heading" => "1. Chapter", "text" => "Method: GET\nPath: /v1/y\nAuth: token\n\nbody" },
    { "heading" => "Note: careful", "text" => "c" }
  ]
)
raise "en lang"       unless html.include?('<html lang="en">')
raise "en toc"        unless html.include?(">Contents</h2>")
raise "en part"       unless html.include?('id="part-I"')
raise "en endpoint"   unless html.include?("/v1/y")
raise "en meta key"   unless html.include?('ep-k">Auth')
raise "en callout"    unless html.include?('class="callout c-info"')
raise "en page word"  unless html.include?('name="doc-page-word" content="Page"')
raise "vi absent"     if html.include?("Mục lục")

# --- locale presets: "en" string and preset + override ---------------------------
html = build(
  "title" => "T", "locale" => "en",
  "sections" => [
    { "heading" => "Part I — Group", "text" => "d" },
    { "heading" => "1. Chapter", "text" => "Method: GET\nPath: /v1/z\n\nbody" },
    { "heading" => "Note: careful", "text" => "c" }
  ]
)
raise "preset lang"    unless html.include?('<html lang="en">')
raise "preset toc"     unless html.include?(">Contents</h2>")
raise "preset part"    unless html.include?('id="part-I"')
raise "preset path"    unless html.include?("/v1/z")
raise "preset callout" unless html.include?('class="callout c-info"')
raise "no branding"    if html.include?("Nanoco")

html = build("title" => "T", "locale" => { "preset" => "en", "toc" => "Index" },
             "sections" => [])
raise "preset+override" unless html.include?(">Index</h2>") && html.include?('lang="en"')

# --- boldTerms still spec-driven ------------------------------------------------
html = build("sections" => [{ "heading" => "1. A", "text" => "retry now" }],
             "boldTerms" => [])
raise "boldTerms off" if html.include?("<strong>retry</strong>")

puts "ok — all structural checks passed"
