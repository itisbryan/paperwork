# frozen_string_literal: true

# paperwork — build a polished single HTML document from a spec.json (any structured doc: API guides, SOPs, manuals, reports),
# then shell out to Playwright (verify-render.cjs) to render the PDF + screenshot.
#
# Ruby port of the original build-html.cjs. Same spec format, same output.
# Features derived automatically from the spec (no content rewrite needed):
#   - Cover page + auto Table of Contents (main numbered sections)
#   - Endpoint cards (sections whose text starts with "Method:")
#   - Callout boxes (headings starting with Lưu ý / Ghi chú / Khuyến nghị / Cảnh báo)
#   - HTTP method pills and status-code badges inside tables
#   - Screenshot figures (section.image {src, caption}; no src -> placeholder slot)
#   - Each main section starts on a new printed page; Mermaid diagrams inlined

require "json"
require "fileutils"

module Paperwork
  VERSION = "0.1.0"

  # Gem root — assets/ and verify-render.cjs live here, located relative to this
  # file so the tool works from any install location.
  def self.root
    File.expand_path("..", __dir__)
  end
end

require_relative "paperwork/builder"
require_relative "paperwork/production"
require_relative "paperwork/cli"
