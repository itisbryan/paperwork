# frozen_string_literal: true

# Builder — document assembly: TOC, cover meta, and the page template
# (the CSS heredoc stays inline here by convention — see CLAUDE.md).
module Paperwork
  class Builder
    private

    def toc_items
      @toc_items ||= sections.each_with_object([]) do |s, acc|
        if part?(s["heading"])
          p = part_parts(s["heading"])
          acc << { part: true, id: p[:id], label: p[:label], title: p[:title] }
        elsif s["heading"] && main?(s["heading"])
          h = heading_parts(s["heading"])
          acc << { num: h[:num], title: h[:title] }
        end
      end
    end

    def chapter_count = toc_items.count { |t| !t[:part] }

    def toc_html
      toc_items.map do |t|
        if t[:part]
          %(<li class="toc-part"><a href="##{t[:id]}"><span class="toc-part-label">#{esc(t[:label])}</span><span class="toc-part-title">#{fmt(t[:title])}</span></a></li>)
        else
          %(<li class="toc-chap"><a href="#sec-#{t[:num]}"><span class="toc-num">#{esc(t[:num])}</span><span class="toc-title">#{fmt(t[:title])}</span><span class="toc-dots"></span></a></li>)
        end
      end.join
    end

    def meta_rows
      return "" unless @spec["meta"]

      @spec["meta"].map { |k, v| %(<div class="cm-row"><span class="cm-k">#{esc(k)}</span><span class="cm-v">#{esc(v)}</span></div>) }.join
    end

    def build
      accent = @accent
      cover_foot = @spec["footer"] ? esc(@spec["footer"]) : esc(@t["cover_foot"])
      subtitle = @spec["subtitle"] ? %(<p class="cover-sub">#{esc(@spec['subtitle'])}</p>) : ""

      <<~HTML
        <!DOCTYPE html>
        <html lang="#{esc(@t['lang'])}"><head>
        <meta charset="utf-8">
        <meta name="viewport" content="width=device-width, initial-scale=1">
        <title>#{fmt(@spec['title'] || @t['default_title'])}</title>
        <meta name="doc-footer" content="#{esc(@spec['footer'] || '')}">
        <meta name="doc-page-word" content="#{esc(@t['page'])}">

        <style>
          :root{
            --accent:#{accent}; --accent-dark:#083b73; --ink:#1f2430; --muted:#6b7280;
            --line:#e5e7eb; --code-bg:#f6f8fa; --soft:#f8fafc;
          }
          *{box-sizing:border-box;}
          html{ -webkit-print-color-adjust:exact; print-color-adjust:exact; }
          body{margin:0;background:#eceef1;color:var(--ink);
            font-family:-apple-system,BlinkMacSystemFont,"Segoe UI",Roboto,"Be Vietnam Pro","Helvetica Neue",Arial,sans-serif;
            font-size:14.5px;line-height:1.62;}
          .page{max-width:980px;margin:0 auto;background:#fff;}
          .body-pad{padding:18px 60px 70px;}

          /* Cover */
          .cover{position:relative;min-height:247mm;display:flex;flex-direction:column;
            color:#fff;background:linear-gradient(150deg,var(--accent) 0%,var(--accent-dark) 100%);overflow:hidden;}
          .cover::after{content:"";position:absolute;right:-120px;bottom:-120px;width:420px;height:420px;
            border-radius:50%;background:rgba(255,255,255,.07);}
          .cover::before{content:"";position:absolute;left:-80px;top:-80px;width:260px;height:260px;
            border-radius:50%;background:rgba(255,255,255,.06);}
          .cover-inner{position:relative;z-index:1;padding:84px 64px;display:flex;flex-direction:column;height:100%;flex:1;}
          .doc-tag{display:inline-block;align-self:flex-start;border:1px solid rgba(255,255,255,.6);
            color:#fff;font-size:11px;letter-spacing:.16em;padding:5px 12px;border-radius:30px;margin-bottom:40px;}
          .cover-title{font-size:42px;line-height:1.12;font-weight:800;margin:0 0 14px;max-width:18ch;}
          .cover-sub{font-size:18px;opacity:.92;margin:0 0 48px;max-width:46ch;}
          .cover-meta{background:rgba(255,255,255,.12);border:1px solid rgba(255,255,255,.18);
            border-radius:14px;padding:18px 22px;max-width:560px;backdrop-filter:blur(2px);}
          .cm-row{display:flex;gap:14px;padding:5px 0;font-size:13.5px;}
          .cm-k{opacity:.9;min-width:200px;font-weight:700;}
          .cm-v{font-weight:600;}
          .cover-foot{margin-top:auto;padding-top:40px;font-size:13px;opacity:.85;}

          /* TOC */
          .toc{break-before:page;padding:54px 60px;}
          .toc h2{color:var(--accent);font-size:24px;margin:0 0 22px;letter-spacing:.01em;}
          .toc ol{list-style:none;margin:0;padding:0;counter-reset:none;}
          .toc li{margin:0 0 4px;}
          .toc a{display:flex;align-items:baseline;gap:10px;text-decoration:none;color:var(--ink);
            padding:9px 0;border-bottom:1px solid var(--line);}
          .toc-num{display:inline-flex;align-items:center;justify-content:center;min-width:30px;height:24px;
            background:var(--accent);color:#fff;border-radius:6px;font-size:12.5px;font-weight:700;}
          .toc-title{font-weight:600;}
          .toc-dots{flex:1;}
          .toc-part{margin:18px 0 2px;}
          .toc-part:first-child{margin-top:4px;}
          .toc-part a{display:flex;align-items:baseline;gap:11px;border-bottom:2px solid var(--accent);padding:8px 0 6px;}
          .toc-part-label{font-size:11px;letter-spacing:.13em;text-transform:uppercase;color:var(--accent);font-weight:800;white-space:nowrap;}
          .toc-part-title{font-weight:800;color:var(--accent-dark);font-size:15px;}
          .toc-chap{margin-left:16px;}

          /* Role-group divider banner */
          .part-cover{break-before:page;break-inside:avoid;margin:0 0 6px;padding:30px 34px;border-radius:14px;
            color:#fff;background:linear-gradient(135deg,var(--accent),var(--accent-dark));box-shadow:0 2px 6px rgba(16,24,40,.12);}
          .part-label{display:inline-block;font-size:11px;letter-spacing:.18em;text-transform:uppercase;
            border:1px solid rgba(255,255,255,.55);padding:4px 13px;border-radius:30px;margin-bottom:14px;}
          h2.part-title{font-size:30px;font-weight:800;margin:0 0 12px;line-height:1.15;color:#fff;border:0;padding:0;display:block;}
          .part-roles{font-size:13.5px;font-weight:700;opacity:.95;margin-bottom:8px;}
          .part-sub{font-size:14.5px;opacity:.92;max-width:60ch;margin:0;}

          /* Sections */
          .section{margin:0 0 4px;}
          .section-top{padding-top:8px;}
          .section-roles{font-size:12.8px;font-weight:700;color:var(--accent-dark);background:#eef2ff;
            border-left:3px solid var(--accent);padding:7px 10px;border-radius:6px;margin:-4px 0 10px;}
          h2.h-top{display:flex;align-items:center;gap:12px;color:var(--accent-dark);font-size:21px;
            margin:24px 0 14px;padding-bottom:10px;border-bottom:1px solid var(--line);}
          .chip{display:inline-flex;align-items:center;justify-content:center;min-width:34px;height:30px;
            padding:0 8px;background:var(--accent);color:#fff;border-radius:8px;font-size:15px;font-weight:800;}
          h3.h-sub{display:flex;align-items:center;gap:9px;color:var(--accent);font-size:16px;margin:22px 0 8px;}
          .chip-sm{display:inline-flex;align-items:center;justify-content:center;height:21px;padding:0 7px;
            background:#e7f0fb;color:var(--accent-dark);border-radius:6px;font-size:12px;font-weight:700;}
          h3.h-sub3{font-size:14px;color:var(--accent-dark);margin:15px 0 6px;}
          h3.h-sub3 .chip-sm{background:#eef1f5;color:#475569;height:19px;font-size:11px;}
          p{margin:8px 0;}

          /* Endpoint card */
          .endpoint{border:1px solid var(--line);border-radius:12px;overflow:hidden;margin:10px 0 16px;
            box-shadow:0 1px 2px rgba(16,24,40,.04);}
          .ep-head{display:flex;align-items:center;gap:12px;padding:13px 16px;background:var(--soft);border-bottom:1px solid var(--line);}
          .ep-path{font-family:"SF Mono",Menlo,Monaco,Consolas,monospace;font-size:13.5px;font-weight:600;
            font-style:italic;color:var(--ink);word-break:break-all;}
          .ep-meta{display:flex;flex-wrap:wrap;gap:10px 28px;padding:12px 16px;}
          .ep-cell{display:flex;flex-direction:column;}
          .ep-k{font-size:11.5px;letter-spacing:.02em;color:var(--muted);font-weight:700;}
          .ep-v{font-size:13.5px;font-weight:600;}

          /* Method pills + status badges */
          .method{display:inline-flex;align-items:center;height:22px;padding:0 10px;border-radius:6px;
            font-size:11.5px;font-weight:800;letter-spacing:.04em;color:#fff;}
          .m-GET{background:#15803d;} .m-POST{background:var(--accent);} .m-PUT{background:#b45309;}
          .m-PATCH{background:#0e7490;} .m-DELETE{background:#b91c1c;}
          .stat{display:inline-block;min-width:38px;text-align:center;padding:1px 8px;border-radius:5px;
            font-weight:700;font-size:12px;margin-right:6px;}
          .s1{background:#e5e7eb;color:#374151;} .s2{background:#dcfce7;color:#166534;}
          .s3{background:#dbeafe;color:#1e40af;} .s4{background:#fef3c7;color:#92400e;}
          .s5{background:#fee2e2;color:#991b1b;}

          /* Tables */
          table{width:100%;border-collapse:separate;border-spacing:0;margin:12px 0 18px;font-size:13px;
            border:1px solid var(--line);border-radius:10px;overflow:hidden;}
          th{background:var(--accent);color:#fff;text-align:left;padding:9px 11px;font-weight:600;vertical-align:top;font-size:12.5px;}
          td{padding:8px 11px;border-top:1px solid var(--line);vertical-align:top;}
          td:first-child{font-weight:700;}
          tbody tr:nth-child(even){background:var(--soft);}

          /* Code */
          pre.code{background:#f8fafc;border:1px solid #e3e8ef;border-radius:10px;padding:14px 16px;
            overflow:auto;margin:10px 0 18px;box-shadow:0 1px 2px rgba(16,24,40,.04);}
          .codeblock{margin:10px 0 18px;border-radius:10px;overflow:hidden;border:1px solid #d8dee4;
            box-shadow:0 1px 3px rgba(16,24,40,.06);}
          .cb-bar{display:flex;align-items:center;justify-content:space-between;background:#f1f3f5;padding:8px 13px;border-bottom:1px solid #e3e8ef;}
          .cb-dots{display:inline-flex;gap:7px;}
          .cb-dots i{width:11px;height:11px;border-radius:50%;display:inline-block;}
          .cb-dots i:nth-child(1){background:#ff5f56;} .cb-dots i:nth-child(2){background:#ffbd2e;} .cb-dots i:nth-child(3){background:#27c93f;}
          .cb-lang{font-size:10.5px;letter-spacing:.08em;color:#6b7280;text-transform:uppercase;font-weight:600;}
          .codeblock pre.code{margin:0;background:#f8fafc;border:0;border-radius:0;box-shadow:none;padding:14px 16px;}
          .codeblock pre.code code{color:#1f2937;}
          .codeblock .t-key{color:#0550ae;} .codeblock .t-str{color:#0a7d33;} .codeblock .t-num{color:#b45309;}
          .codeblock .t-lit{color:#cf222e;} .codeblock .t-com{color:#6e7781;font-style:italic;}
          .codeblock .t-flag{color:#8250df;} .codeblock .t-kw{color:#cf222e;}
          pre.code code{font-family:"SF Mono",Menlo,Monaco,Consolas,"Courier New",monospace;font-size:12px;line-height:1.55;white-space:pre;}
          code.ic{font-family:"SF Mono",Menlo,Monaco,Consolas,"Courier New",monospace;background:#eef1f5;
            color:#334155;padding:1px 5px;border-radius:4px;font-size:.86em;font-weight:500;white-space:nowrap;}
          em.path{font-style:italic;font-family:"SF Mono",Menlo,Monaco,Consolas,"Courier New",monospace;color:var(--ink);}

          /* Diagrams */
          figure.diagram{background:#fff;border:1px solid var(--line);border-radius:12px;padding:16px;margin:14px 0 20px;text-align:center;overflow:auto;}
          .mermaid{font-size:13px;}

          /* Screenshots / image slots */
          figure.shot{margin:14px 0 20px;}
          .shot-img{max-width:100%;display:block;margin-inline:auto;border:1px solid var(--line);border-radius:10px;box-shadow:0 1px 3px rgba(16,24,40,.08);}
          .shot-cap{font-size:12.5px;color:var(--muted);font-style:italic;text-align:center;margin-top:7px;}
          .shot-row{display:grid;grid-template-columns:repeat(2,minmax(0,1fr));gap:18px;align-items:start;margin:14px 0 20px;}
          .shot-row .shot{margin:0;}
          .shot-empty .shot-ph{display:flex;flex-direction:column;align-items:center;gap:7px;text-align:center;
            padding:30px 22px;border:2px dashed #c7d2e0;border-radius:12px;
            background:repeating-linear-gradient(45deg,#fbfcfe,#fbfcfe 11px,#f1f4f9 11px,#f1f4f9 22px);}
          .shot-ph-tx{font-weight:700;color:#475569;font-size:13.5px;}
          .shot-ph-sub{font-size:11px;letter-spacing:.06em;text-transform:uppercase;color:#9aa6b6;}

          /* Callouts */
          .callout{border-radius:12px;padding:14px 18px;margin:12px 0 18px;border:1px solid var(--line);}
          .callout .c-head{display:flex;align-items:center;gap:10px;font-weight:700;margin-bottom:6px;}
          .c-tag{font-size:10px;letter-spacing:.07em;padding:3px 9px;border-radius:20px;color:#fff;text-transform:none;}
          .callout .c-title{color:var(--ink);}
          .callout .c-body p{margin:4px 0;}
          .c-info{background:#f3f8ff;border-color:#d7e6fb;} .c-info .c-tag{background:var(--accent);}
          .c-warn{background:#fffdf4;border-color:#f4e6bf;} .c-warn .c-tag{background:#d97706;}
          .c-ok{background:#f4fdf6;border-color:#cdeed6;} .c-ok .c-tag{background:#16a34a;}
          .c-danger{background:#fef5f5;border-color:#f7d6d6;} .c-danger .c-tag{background:#dc2626;}

          mark.hl{background:#fff3bf;color:inherit;padding:0 3px;border-radius:3px;box-decoration-break:clone;-webkit-box-decoration-break:clone;}

          @media print{
            body{background:#fff;}
            .page{max-width:none;}
            .body-pad{padding:0;break-before:page;}
            .toc{break-before:page;}
            .shot-row{grid-template-columns:repeat(2,minmax(0,1fr));gap:14px;}
            tr,figure.diagram,.endpoint,.callout,figure.shot-empty{break-inside:avoid;}
            pre.code,.codeblock{break-inside:auto;}
            h2,h3{break-after:avoid;}
            .body-pad>.part-cover:first-child{break-before:avoid;}
          }
        </style>
        </head>
        <body>
          <main class="page">
            <section class="cover">
              <div class="cover-inner">
                <span class="doc-tag">#{esc(@spec['tag'] || @t['tag'])}</span>
                <h1 class="cover-title">#{fmt(@spec['title'] || '')}</h1>
                #{subtitle}
                <div class="cover-meta">#{meta_rows}</div>
                <div class="cover-foot">#{cover_foot}</div>
              </div>
            </section>

            <nav class="toc">
              <h2>#{esc(@t['toc'])}</h2>
              <ol>#{toc_html}</ol>
            </nav>

            <div class="body-pad">
              #{sections.map { |s| render_section(s) }.join("\n")}
            </div>
          </main>
          <script>#{@mermaid_lib}</script>
          <script>
            (function(){
              var ns=(typeof __esbuild_esm_mermaid!=="undefined")?__esbuild_esm_mermaid:null;
              var m=window.mermaid||(ns&&(ns.default||ns));
              if(!m||!m.initialize){console.error("Mermaid not loaded");return;}
              function boot(){
                m.initialize({startOnLoad:false,theme:"neutral",
                  themeVariables:{primaryColor:"#eaf2fb",primaryBorderColor:"#{accent}",actorBorder:"#{accent}",actorBkg:"#eaf2fb"},
                  sequence:{showSequenceNumbers:true,useMaxWidth:true,wrap:true,mirrorActors:false}});
                try{m.run?m.run():m.init(undefined,".mermaid");}catch(e){console.error("Mermaid render error",e);}
              }
              if(document.readyState==="loading")document.addEventListener("DOMContentLoaded",boot);else boot();
            })();
          </script>
        </body></html>
      HTML
    end
  end
end
