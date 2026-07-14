#!/usr/bin/env node
// Headless verification of the generated HTML: confirms Mermaid diagrams render
// to SVG with no syntax errors, captures a screenshot, and writes a PDF.
// Usage: node verify-render.cjs <in.html> <screenshot.png> <out.pdf>
"use strict";
const path = require("path");
const { chromium } = require("playwright");

const [, , IN, SHOT, PDF] = process.argv;

(async () => {
  const browser = await chromium.launch();
  const page = await browser.newPage({ viewport: { width: 1100, height: 1400 } });
  const errors = [];
  page.on("console", (m) => { if (m.type() === "error") errors.push(m.text()); });
  page.on("pageerror", (e) => errors.push("pageerror: " + e.message));

  await page.goto("file://" + path.resolve(IN), { waitUntil: "load" });
  const docTitle = await page.evaluate(() => document.title || "Document");
  const docFooter = await page.evaluate(() => {
    const m = document.querySelector('meta[name="doc-footer"]');
    return (m && m.content) || document.title || "";
  });
  const pageWord = await page.evaluate(() => {
    const m = document.querySelector('meta[name="doc-page-word"]');
    return (m && m.content) || "Trang";
  });

  // Wait until every mermaid block has produced an <svg> (count is dynamic).
  const expected = await page.evaluate(() => document.querySelectorAll(".mermaid").length);
  try {
    await page.waitForFunction(
      (n) => document.querySelectorAll(".mermaid svg").length >= n,
      expected,
      { timeout: 15000 }
    );
  } catch (_) { /* fall through to diagnostics */ }

  const diag = await page.evaluate(() => ({
    svgs: document.querySelectorAll(".mermaid svg").length,
    errIcons: document.querySelectorAll(".mermaid .error-icon, .mermaid .error-text").length,
    syntaxText: /Syntax error|mermaid version/i.test(document.body.innerText),
    tables: document.querySelectorAll("table").length,
    codeBlocks: document.querySelectorAll("pre.code").length,
    bodyChars: document.body.innerText.length,
  }));

  await page.screenshot({ path: SHOT, fullPage: true });
  if (PDF) {
    const gray = "color:#9ca3af;font-family:-apple-system,Arial,sans-serif;";
    await page.pdf({
      path: PDF,
      format: "A4",
      printBackground: true,
      displayHeaderFooter: true,
      headerTemplate: `<div style="font-size:8px;${gray}width:100%;padding:0 14mm;text-align:right;">${docTitle.replace(/&/g, "&amp;").replace(/</g, "&lt;")}</div>`,
      footerTemplate: `<div style="font-size:8px;${gray}width:100%;padding:0 14mm;display:flex;justify-content:space-between;">
        <span>${docFooter.replace(/&/g, "&amp;").replace(/</g, "&lt;")}</span>
        <span>${pageWord.replace(/&/g, "&amp;").replace(/</g, "&lt;")} <span class="pageNumber"></span> / <span class="totalPages"></span></span></div>`,
      margin: { top: "16mm", bottom: "16mm", left: "14mm", right: "14mm" },
    });
  }
  await browser.close();

  console.log("mermaid SVGs rendered:", diag.svgs, "(expected " + expected + ")");
  console.log("mermaid error markers:", diag.errIcons, "| syntax-error text:", diag.syntaxText);
  console.log("tables:", diag.tables, "| code blocks:", diag.codeBlocks, "| body chars:", diag.bodyChars);
  console.log("console errors:", errors.length ? errors.slice(0, 5) : "none");
  console.log("screenshot:", SHOT, PDF ? "| pdf: " + PDF : "");

  // Machine-readable summary (deterministic; consumed by Paperwork::NodeRenderer).
  const ok = diag.svgs >= expected && diag.errIcons === 0 && !diag.syntaxText;
  console.log("PAPERWORK_RESULT " + JSON.stringify({
    ok,
    mermaid_expected: expected,
    mermaid_rendered: diag.svgs,
    errors: diag.errIcons,
    tables: diag.tables,
    code_blocks: diag.codeBlocks,
  }));
  process.exit(ok ? 0 : 1);
})().catch((e) => { console.error("FATAL", e.message); process.exit(2); });
