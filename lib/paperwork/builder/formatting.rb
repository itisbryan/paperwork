# frozen_string_literal: true

# Builder — inline text formatting + code-block syntax highlighting.
module Paperwork
  class Builder
    private

    # --- text formatting -------------------------------------------------

    def esc(s)
      (s.nil? ? "" : s.to_s).gsub("&", "&amp;").gsub("<", "&lt;").gsub(">", "&gt;")
    end

    # ASCII arrows -> Unicode glyphs (longest first). Applied to prose/headings/title,
    # never to code blocks.
    def arrows(s)
      (s.nil? ? "" : s.to_s).gsub("<->", "⇄").gsub("->", "→").gsub("<-", "←")
    end

    # Plain formatting: arrows + escape.
    def fmt(s) = esc(arrows(s))

    # Bold acronyms + whitelisted English FIRST, then wrap remaining identifiers as
    # code chips (chip pass last so "code" inside <code> is never re-matched).
    def bold_tokens(s)
      s = s.gsub(ACR_RE) { "<strong>#{$~[0]}</strong>" }
      s = s.gsub(@en_re) { "<strong>#{$~[0]}</strong>" } if @en_re
      s.gsub(CODE_RE) { "<code class=\"ic\">#{$~[0]}</code>" }
    end

    # Inline: arrows + escape + bold tech terms, then ==text== -> highlight.
    def inline(s)
      bold_tokens(esc(arrows(s))).gsub(/==(.+?)==/) { "<mark class=\"hl\">#{$1}</mark>" }
    end

    def render_text(t)
      t.split(/\n{2,}/).map { |p| "<p>#{inline(p).gsub("\n", "<br>")}</p>" }.join("\n")
    end

    # --- code blocks -----------------------------------------------------

    def code_lang(c)
      t = c.to_s.split("\n").map(&:strip).find { |l| !l.empty? && !l.start_with?("//") } || ""
      return "cURL" if /^curl\b/.match?(t)
      return "HTTP" if /^(POST|GET|PUT|PATCH|DELETE)\s/.match?(t)
      return "JSON" if /^[\{\[]/.match?(t)

      "Code"
    end

    def hl_json(s)
      s.gsub(%r{(//[^\n]*)|("(?:[^"\\]|\\.)*")(\s*:)?|\b(true|false|null)\b|(-?\d+(?:\.\d+)?)}) do
        m = $~
        if m[1] then "<span class=\"t-com\">#{m[1]}</span>"
        elsif m[2] then m[3] ? "<span class=\"t-key\">#{m[2]}</span>#{m[3]}" : "<span class=\"t-str\">#{m[2]}</span>"
        elsif m[4] then "<span class=\"t-lit\">#{m[4]}</span>"
        elsif m[5] then "<span class=\"t-num\">#{m[5]}</span>"
        else m[0]
        end
      end
    end

    def hl_bash(s)
      s.gsub(/(#[^\n]*)|("(?:[^"\\]|\\.)*"|'(?:[^'\\]|\\.)*')|(^|\s)(-{1,2}[A-Za-z][\w-]*)|\b(curl|POST|GET|PUT|PATCH|DELETE)\b/) do
        m = $~
        if m[1] then "<span class=\"t-com\">#{m[1]}</span>"
        elsif m[2] then "<span class=\"t-str\">#{m[2]}</span>"
        elsif m[4] then "#{m[3]}<span class=\"t-flag\">#{m[4]}</span>"
        else "<span class=\"t-kw\">#{m[5]}</span>"
        end
      end
    end

    def code_block(code)
      lang = code_lang(code)
      inner = lang == "JSON" ? hl_json(esc(code)) : hl_bash(esc(code))
      %(<div class="codeblock"><div class="cb-bar"><span class="cb-dots"><i></i><i></i><i></i></span>) +
        %(<span class="cb-lang">#{lang}</span></div>) +
        %(<pre class="code"><code>#{inner}</code></pre></div>)
    end
  end
end
