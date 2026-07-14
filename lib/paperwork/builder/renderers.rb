# frozen_string_literal: true

# Builder — content-driven section classification and per-section renderers
# (headings, callouts, endpoint cards, tables, images, part dividers).
module Paperwork
  class Builder
    private

    # --- heading / section classification --------------------------------

    def main?(h) = /^\d+\.(?!\d)/.match?((h || "").strip)          # "6." but not "6.1."
    def part?(h) = @part_re.match?((h || "").strip)                # role-group divider

    # "Phần III — Điều phối" -> {label:"Phần III", id:"part-III", title:"Điều phối"}
    def part_parts(h)
      if (m = (h || "").match(/^(#{Regexp.escape(@t['part'])}\s+([IVX0-9]+))\s*[—–-]\s*(.*)$/i))
        { label: m[1], id: "part-#{m[2]}", title: m[3] }
      else
        { label: @t["part"], id: "part", title: h || "" }
      end
    end

    # Up to 3 numeric levels: "6.", "6.1.", "6.1.2." (main? still flags only "N.").
    def heading_parts(h)
      if (m = (h || "").match(/^(\d+(?:\.\d+){0,2}[a-z]?)\.\s*(.*)$/))
        { num: m[1], title: m[2] }
      else
        { num: "", title: h || "" }
      end
    end

    def callout_type(heading)
      h = (heading || "").downcase
      @t["callouts"].each do |prefix, (cls, tag)|
        return { cls: cls, tag: tag } if h.start_with?(prefix)
      end
      nil
    end

    # --- tables ----------------------------------------------------------

    def cell_html(c)
      raw = (c.nil? ? "" : c.to_s).strip
      return %(<em class="path">#{esc(raw)}</em>) if raw.start_with?("/")

      if (st = raw.match(/^(\d{3})(\b[\s\S]*)$/))
        code = st[1].to_i
        cls = code < 200 ? "s1" : code < 300 ? "s2" : code < 400 ? "s3" : code < 500 ? "s4" : "s5"
        return %(<span class="stat #{cls}">#{st[1]}</span>#{esc(st[2])})
      end
      return %(<span class="method m-#{raw}">#{raw}</span>) if /^(GET|POST|PUT|PATCH|DELETE)$/.match?(raw)

      inline(c)
    end

    def render_table(table)
      columns = table["columns"] || []
      rows = table["rows"] || []
      widths = table["widths"]
      cols = ""
      if widths.is_a?(Array) && widths.length == columns.length
        sum = widths.sum
        sum = 1 if sum.zero?
        cols = "<colgroup>#{widths.map { |w| %(<col style="width:#{format('%.2f', (w.to_f / sum * 100))}%">) }.join}</colgroup>"
      end
      head = "<thead><tr>#{columns.map { |c| "<th>#{esc(c)}</th>" }.join}</tr></thead>"
      body = "<tbody>#{rows.map { |r| "<tr>#{r.map { |c| "<td>#{cell_html(c)}</td>" }.join}</tr>" }.join("\n")}</tbody>"
      "<table>#{cols}#{head}#{body}</table>"
    end

    # --- endpoint cards --------------------------------------------------

    def parse_endpoint(text)
      lines = text.split("\n")
      key_re = @ep_key_re
      meta = []
      i = 0
      while i < lines.length && key_re.match?(lines[i])
        m = lines[i].match(key_re)
        meta << [m[1], m[2].strip]
        i += 1
      end
      i += 1 while i < lines.length && lines[i].strip.empty?
      { meta: meta, rest: lines[i..].join("\n").strip }
    end

    def render_endpoint(text)
      parsed = parse_endpoint(text)
      meta = parsed[:meta]
      get = ->(k) { (meta.find { |kk, _| kk == k } || [])[1] }
      method = get.call("Method")
      path = @t["path_keys"].filter_map { |k| get.call(k) }.first
      others = meta.reject { |k, _| k == "Method" || @t["path_keys"].include?(k) }
      html = +%(<div class="endpoint"><div class="ep-head">)
      html << %(<span class="method m-#{esc(method)}">#{esc(method)}</span>) if method
      html << %(<span class="ep-path">#{fmt(path)}</span>) if path
      html << "</div>"
      unless others.empty?
        html << %(<div class="ep-meta">) +
                others.map { |k, v| %(<div class="ep-cell"><span class="ep-k">#{esc(k)}</span><span class="ep-v">#{inline(v)}</span></div>) }.join +
                "</div>"
      end
      html << "</div>"
      html << render_text(parsed[:rest]) unless parsed[:rest].empty?
      html
    end

    def render_heading(h)
      parts = heading_parts(h)
      num = parts[:num]
      title = parts[:title]
      if main?(h)
        return %(<h2 id="sec-#{num}" class="h-top"><span class="chip">#{esc(num)}</span><span>#{fmt(title)}</span></h2>)
      end

      deep = num.split(".").length >= 3 ? " h-sub3" : ""
      chip = num.empty? ? "" : %(<span class="chip-sm">#{esc(num)}</span>)
      %(<h3 class="h-sub#{deep}">#{chip}<span>#{fmt(title)}</span></h3>)
    end

    # --- images ----------------------------------------------------------

    def on_disk?(src)
      File.exist?(File.expand_path(src, @spec_dir))
    end

    # Screenshots are captured at 2x device scale; emit width = pngWidth/2 so each
    # renders at its true size (max-width:100% still caps wide shots to the column).
    def img_width_attr(src)
      b = File.binread(File.expand_path(src, @spec_dir))
      if b[0, 8].unpack1("H*") == "89504e470d0a1a0a"
        return %( width="#{(b[16, 4].unpack1('N') / 2.0).round}")
      end

      ""
    rescue StandardError
      ""
    end

    def render_image(img)
      return "" unless img

      if img["src"] && on_disk?(img["src"])
        cap = img["caption"] ? %(<figcaption class="shot-cap">#{inline(img['caption'])}</figcaption>) : ""
        width = numeric?(img["width"]) ? %( width="#{img['width'].to_f.round}") : img_width_attr(img["src"])
        return %(<figure class="shot"><img class="shot-img"#{width} src="#{esc(img['src'])}" alt="#{esc(img['caption'] || '')}">#{cap}</figure>)
      end

      label = esc(img["caption"] || img["placeholder"] || @t["img_label"])
      target = img["src"] ? "#{@t['img_save']}: #{esc(img['src'])}" : @t["img_insert"]
      %(<figure class="shot shot-empty"><div class="shot-ph">) +
        %(<svg xmlns="http://www.w3.org/2000/svg" width="26" height="26" viewBox="0 0 24 24" fill="none" stroke="#94a3b8" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"><rect x="3" y="3" width="18" height="18" rx="2" ry="2"/><circle cx="9" cy="9" r="2"/><path d="m21 15-3.086-3.086a2 2 0 0 0-2.828 0L6 21"/></svg>) +
        %(<span class="shot-ph-tx">#{@t['img_screenshot']}: #{label}</span>) +
        %(<span class="shot-ph-sub">#{target}</span></div></figure>)
    end

    def render_images(images)
      return "" unless images.is_a?(Array) && !images.empty?
      return render_image(images[0]) if images.length == 1

      %(<div class="shot-row">#{images.map { |i| render_image(i) }.join}</div>)
    end

    def numeric?(v)
      return false if v.nil?

      Float(v)
      true
    rescue ArgumentError, TypeError
      false
    end

    # --- parts / sections ------------------------------------------------

    def render_part(s)
      p = part_parts(s["heading"])
      roles = s["roles"] ? %(<div class="part-roles">#{inline(s['roles'])}</div>) : ""
      sub = s["text"] ? %(<p class="part-sub">#{inline(s['text'])}</p>) : ""
      %(<section class="part-cover" id="#{p[:id]}"><span class="part-label">#{esc(p[:label])}</span>) +
        %(<h2 class="part-title">#{fmt(p[:title])}</h2>#{roles}#{sub}</section>)
    end

    def render_section(s)
      return render_part(s) if part?(s["heading"])

      callout = s["heading"] ? callout_type(s["heading"]) : nil
      if callout
        body = +""
        body << render_text(s["text"]) if s["text"]
        body << code_block(s["code"]) if s["code"]
        body << render_table(s["table"]) if s["table"]
        title = heading_parts(s["heading"])[:title]
        callout_title = (title || s["heading"] || "").sub(@callout_strip_re, "")
        return %(<section class="callout #{callout[:cls]}">) +
               %(<div class="c-head"><span class="c-tag">#{callout[:tag]}</span><span class="c-title">#{esc(callout_title)}</span></div>) +
               %(<div class="c-body">#{body}</div></section>)
      end

      cls = main?(s["heading"]) ? "section section-top" : "section"
      html = +%(<section class="#{cls}">)
      html << render_heading(s["heading"]) if s["heading"]
      html << %(<div class="section-roles">#{inline(s['roles'])}</div>) if s["roles"]
      if s["text"] && /^Method\s*:/.match?(s["text"].strip)
        html << render_endpoint(s["text"])
      elsif s["text"]
        html << render_text(s["text"])
      end
      html << render_image(s["image"]) if s["image"]
      html << render_images(s["images"]) if s["images"].is_a?(Array)
      if s["mermaid"]
        html << %(<figure class="diagram"><pre class="mermaid">#{esc(s['mermaid'])}</pre></figure>)
      elsif s["code"]
        html << code_block(s["code"])
      end
      html << render_table(s["table"]) if s["table"]
      html << "</section>"
      html
    end
  end
end
