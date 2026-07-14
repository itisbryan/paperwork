# frozen_string_literal: true

require_relative "lib/paperwork"

Gem::Specification.new do |spec|
  spec.name        = "paperwork"
  spec.version     = Paperwork::VERSION
  spec.summary     = "Build polished HTML + PDF documents from a spec.json."
  spec.description = "Ruby CLI that renders a spec.json (API guides, SOPs, manuals, reports) " \
                     "to a styled single-file HTML (Mermaid diagrams, callouts, tables, auto TOC, " \
                     "optional endpoint cards) and shells out to Playwright for the PDF + screenshot."
  spec.authors     = ["itisbryan"]
  spec.license     = "MIT"
  spec.required_ruby_version = ">= 3.0"

  spec.files = Dir["lib/**/*.rb", "bin/*", "verify-render.cjs", "assets/*", "package.json", "README.md"]
  spec.bindir      = "bin"
  spec.executables = ["paperwork"]
end
