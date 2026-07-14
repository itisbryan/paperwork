# frozen_string_literal: true

require "json"

module Paperwork
  # Turns a parsed spec into the single-file HTML document.
  #
  # One class, split across topic files (reopened class, no sub-objects):
  #   builder.rb            — state, constants, public interface
  #   builder/formatting.rb — inline text formatting + syntax highlighting
  #   builder/renderers.rb  — section classification + per-section renderers
  #   builder/template.rb   — TOC + page template (CSS heredoc lives here)
  class Builder
    ACCENT_DEFAULT = "#0a6ed1"

    # Identifiers (snake_case / kebab / dotted) and CamelCase class names -> code chips.
    CODE_RE = /[A-Za-z][A-Za-z0-9]*(?:[_.\-][A-Za-z0-9]+)+|[A-Z][a-z]+(?:[A-Z][a-z]*)+/
    # ALL-CAPS acronyms (SAP, WMS, HTTP, ...) -> bold.
    ACR_RE = /\b[A-ZĐ]{2,}\b/
    # Default whitelisted terms -> bold (case-insensitive). Vietnamese tech-doc tuned.
    # Override per-spec with a top-level "boldTerms": [...] array, or "boldTerms": []
    # to disable. Terms are matched as regex alternatives, so "payloads?" etc. work.
    EN_TERMS = [
      "Delivery Order", "Best Practices", "master data", "secure compare", "storage bin",
      "idempotent", "payloads?", "headers?", "polling", "retry", "backoff", "batch",
      "pickup", "enum", "epoch", "namespace", "envelope", "sanitize", "cache",
      "secure", "compare", "storage", "inbound", "outbound", "endpoints?",
      "requests?", "responses?", "Authentication", "message", "details",
      "null", "object", "string", "integer", "boolean", "uuid", "datetime", "jsonb",
      "true", "false", "pending"
    ].freeze

    # All human-visible strings + content-detection vocabulary. Vietnamese defaults
    # (backward compatible with existing specs). Per-spec: "locale": "en" picks a
    # preset, "locale": {...} overrides any subset, or combine via {"preset": "en", ...}.
    STRINGS = {
      "lang" => "vi",
      "default_title" => "Tài liệu",
      "toc" => "Mục lục",
      "tag" => "Internal",
      "cover_foot" => "",
      "part" => "Phần",
      "page" => "Trang",
      # heading prefix (downcased) => [callout css class, tag label]
      "callouts" => {
        "lưu ý" => ["c-warn", "Lưu ý"], "ghi chú" => ["c-info", "Ghi chú"],
        "khuyến nghị" => ["c-ok", "Khuyến nghị"], "cảnh báo" => ["c-danger", "Cảnh báo"]
      },
      # endpoint meta keys; path_keys must be a subset of endpoint_keys
      "endpoint_keys" => ["Method", "Đường dẫn", "Đường dẫn (phía SAP)", "Xác thực", "Xử lý", "Nguồn log"],
      "path_keys" => ["Đường dẫn", "Đường dẫn (phía SAP)"],
      "img_label" => "Ảnh minh hoạ",
      "img_screenshot" => "Ảnh chụp màn hình",
      "img_save" => "Lưu ảnh vào",
      "img_insert" => "Chèn ảnh thực tế tại đây"
    }.freeze

    # Neutral English preset — no client branding, generic detection vocabulary.
    STRINGS_EN = STRINGS.merge(
      "lang" => "en",
      "default_title" => "Documentation",
      "toc" => "Contents",
      "part" => "Part",
      "page" => "Page",
      "callouts" => {
        "note" => ["c-info", "Note"], "warning" => ["c-warn", "Warning"],
        "tip" => ["c-ok", "Tip"], "danger" => ["c-danger", "Danger"]
      },
      "endpoint_keys" => ["Method", "Path", "Auth", "Handler", "Log source"],
      "path_keys" => ["Path"],
      "img_label" => "Illustration",
      "img_screenshot" => "Screenshot",
      "img_save" => "Save image to",
      "img_insert" => "Insert the actual image here"
    ).freeze

    LOCALES = { "vi" => STRINGS, "en" => STRINGS_EN }.freeze

    # "en" | {"preset" => "en", ...overrides} | {...overrides on default} | nil
    def self.resolve_locale(locale)
      return STRINGS unless locale
      return LOCALES.fetch(locale) if locale.is_a?(String)

      LOCALES.fetch(locale["preset"], STRINGS).merge(locale.reject { |k, _| k == "preset" })
    end

    # Path convenience for the CLI; the constructor itself is I/O-free.
    def self.from_files(spec_path, mermaid_path)
      new(JSON.parse(File.read(spec_path)), File.read(mermaid_path),
          spec_dir: File.dirname(File.expand_path(spec_path)))
    end

    def initialize(spec, mermaid_lib, spec_dir: Dir.pwd)
      @spec = spec
      @spec_dir = spec_dir
      @mermaid_lib = mermaid_lib
      @accent = @spec["accentColor"] || ACCENT_DEFAULT
      @t = self.class.resolve_locale(@spec["locale"])
      terms = @spec.fetch("boldTerms", EN_TERMS)
      @en_re = terms.empty? ? nil : Regexp.new('\b(?:' + terms.join("|") + ')\b', Regexp::IGNORECASE)
      @part_re = /^#{Regexp.escape(@t['part'])}\s/i
      @ep_key_re = /^(#{@t['endpoint_keys'].map { |k| Regexp.escape(k) }.join('|')})\s*:\s*(.*)$/
      @callout_strip_re = /^(#{@t['callouts'].values.map { |_, tag| Regexp.escape(tag) }.join('|')})\s*[:—-]\s*/i
    end

    # Pure producer: parsed spec in -> HTML string out, no I/O. Production writes it.
    def to_html
      build
    end

    # Deterministic document stats for the machine-readable Result. Pass the built
    # HTML to avoid rebuilding.
    def stats(html = build)
      { bytes: html.bytesize, sections: sections.length, chapters: chapter_count }
    end

    # Convenience for direct API/one-off use; the workflow path uses #to_html.
    def write(out_path)
      html = build
      File.write(out_path, html)
      puts "#{out_path} (#{(html.bytesize / 1024.0).round} KB, " \
           "#{sections.length} sections, #{chapter_count} chapters)"
      out_path
    end

    private

    def sections = @spec["sections"] || []
  end
end

require_relative "builder/formatting"
require_relative "builder/renderers"
require_relative "builder/template"
