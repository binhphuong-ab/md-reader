// MD Reader — renders Markdown (+ KaTeX math, Mermaid, GFM tables) into #content.
// Swift calls MDR.render(text, dir, keepScroll), MDR.setOutline(on, animate), MDR.setTopInset(px),
// MDR.setTheme('dark' | 'light' | 'paper');
// this page talks back through window.webkit.messageHandlers.mdr.
(() => {
  'use strict';

  const post = (msg) => window.webkit?.messageHandlers?.mdr?.postMessage(msg);
  const narrow = () => window.matchMedia('(max-width: 760px)').matches;
  const $ = (sel) => document.querySelector(sel);
  const ESC = { '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' };
  const escapeHtml = (s) => String(s).replace(/[&<>"']/g, (c) => ESC[c]);

  // ---------- markdown-it setup ----------
  const md = window.markdownit({ html: true, linkify: true, typographer: false });
  md.use(texmath, {
    engine: katex,
    delimiters: ['dollars', 'brackets'], // $…$, $$…$$, \(…\), \[…\]
    katexOptions: { throwOnError: false, strict: 'ignore' },
  });
  md.use(window.markdownitFootnote);
  md.use(window.markdownitTaskLists, { enabled: false, label: true });

  // Fenced blocks: mermaid → placeholder, math → KaTeX, everything else → highlighted code.
  md.renderer.rules.fence = (tokens, idx) => {
    const t = tokens[idx];
    const lang = (t.info || '').trim().split(/\s+/)[0].toLowerCase();
    const src = t.content;
    if (lang === 'mermaid') {
      return `<div class="mermaid-block" data-src="${escapeHtml(src)}"><div class="mermaid-loading">Rendering diagram…</div></div>\n`;
    }
    if (lang === 'math' || lang === 'katex') {
      return `<div class="math-block">${katex.renderToString(src, { displayMode: true, throwOnError: false })}</div>\n`;
    }
    return codeBlock(src, lang);
  };
  md.renderer.rules.code_block = (tokens, idx) => codeBlock(tokens[idx].content, '');

  function codeBlock(src, lang) {
    let body;
    if (lang && hljs.getLanguage(lang)) {
      try { body = hljs.highlight(src, { language: lang, ignoreIllegals: true }).value; } catch (_) {}
    }
    if (body === undefined) body = escapeHtml(src);
    const cls = lang ? ` language-${escapeHtml(lang)}` : '';
    return `<div class="code-block"><div class="code-head"><span class="code-lang">${escapeHtml(lang || 'text')}</span>` +
      `<button class="copy-btn" type="button">Copy</button></div><pre><code class="hljs${cls}">${body}</code></pre></div>\n`;
  }

  // Wide tables scroll sideways instead of squashing.
  md.renderer.rules.table_open = () => '<div class="table-wrap"><table>\n';
  md.renderer.rules.table_close = () => '</table></div>\n';

  // GitHub-style heading ids (Unicode-aware, so Vietnamese headings keep their letters).
  const slugify = (s) => s.trim().toLowerCase().normalize('NFC')
    .replace(/[^\p{L}\p{M}\p{N}\s_-]/gu, '').replace(/\s+/g, '-');
  md.core.ruler.push('heading_ids', (state) => {
    const used = Object.create(null);
    state.tokens.forEach((tok, i) => {
      if (tok.type !== 'heading_open') return;
      const inline = state.tokens[i + 1];
      const text = (inline.children || [])
        .filter((c) => c.type === 'text' || c.type === 'code_inline' || c.type === 'math_inline')
        .map((c) => c.content).join('') || inline.content;
      let slug = slugify(text) || 'section';
      if (slug in used) slug += '-' + (++used[slug]); else used[slug] = 0;
      tok.attrSet('id', slug);
    });
  });

  // ---------- Mermaid ----------
  // 'base' is Mermaid's customisable theme: everything is derived from these colours.
  // Each page theme has its own palette, all built on the same greens.
  const MERMAID_THEMES = {
    // Dark green palette: deep forest fills, muted green borders, sage lines.
    dark: {
      darkMode: true, background: '#1b1e24',
      fill: '#1c3327', fill2: '#213a2d', fill3: '#18261f', text: '#e4efe8', label: '#d6e0da',
      border: '#3f8a62', border2: '#2f6a4b', line: '#7d9688', signal: '#c4d2ca',
      edgeLabel: '#1e2a23', cluster: '#17201b', clusterBorder: '#2f5a43',
      composite: '#161e1a', compositeTitle: '#1f3a2c', alt: '#18241e', activation: '#24402f',
      special: '#5fb886', noteBg: '#3a3424', noteText: '#efe6cf', noteBorder: '#7d6a3e',
      pieText: '#0f1512', pie: ['#4fae7b', '#86c9a0', '#2e7a55', '#b9dcc6', '#c9b26b', '#5a9c9e'],
    },
    // Light: pale mint fills with the same green borders and dark ink.
    light: {
      darkMode: false, background: '#f6f8fa',
      fill: '#e3f1e8', fill2: '#d7eadf', fill3: '#eef6f1', text: '#16251c', label: '#2b3a31',
      border: '#3f8a62', border2: '#6aa585', line: '#5f7a6b', signal: '#3d5246',
      edgeLabel: '#eef5f0', cluster: '#f3f8f5', clusterBorder: '#9cc4ad',
      composite: '#f1f6f3', compositeTitle: '#dcece2', alt: '#eaf3ed', activation: '#cfe6d8',
      special: '#2e7a55', noteBg: '#fbf3d5', noteText: '#5a4a1f', noteBorder: '#d1b867',
      pieText: '#0f1512', pie: ['#3f9a6b', '#86c9a0', '#2a6e4c', '#b9dcc6', '#c9a94f', '#4f8f91'],
    },
    // Paper: sage-green fills on the cream page, brown ink, olive lines.
    paper: {
      darkMode: false, background: '#efe5cd',
      fill: '#dfe6cc', fill2: '#d4dfbf', fill3: '#e9e8d0', text: '#2a2218', label: '#3b3226',
      border: '#4e7d59', border2: '#7d9c76', line: '#7a7058', signal: '#4a4031',
      edgeLabel: '#ede3c8', cluster: '#ebe3c9', clusterBorder: '#b8b48c',
      composite: '#ece4cb', compositeTitle: '#dde3c6', alt: '#e8e2c6', activation: '#cddbb9',
      special: '#3d6e4b', noteBg: '#f6e7b8', noteText: '#4f3f1c', noteBorder: '#c4a75a',
      pieText: '#1e1a10', pie: ['#4e8a5f', '#93b98a', '#356b47', '#c3d4a8', '#c29a48', '#6a8f8a'],
    },
  };

  function initMermaid(theme) {
    const c = MERMAID_THEMES[theme] || MERMAID_THEMES.dark;
    mermaid.initialize({
      startOnLoad: false,
      theme: 'base',
      darkMode: c.darkMode,
      fontFamily: '-apple-system, BlinkMacSystemFont, "SF Pro Text", "Helvetica Neue", system-ui, sans-serif',
      themeVariables: {
        darkMode: c.darkMode,
        background: c.background,
        fontSize: '15px',
        primaryColor: c.fill, primaryTextColor: c.text, primaryBorderColor: c.border,
        secondaryColor: c.fill2, secondaryTextColor: c.text, secondaryBorderColor: c.border,
        tertiaryColor: c.fill3, tertiaryTextColor: c.text, tertiaryBorderColor: c.border2,
        lineColor: c.line,
        textColor: c.label,
        mainBkg: c.fill,
        nodeBorder: c.border,
        edgeLabelBackground: c.edgeLabel,
        clusterBkg: c.cluster,
        clusterBorder: c.clusterBorder,
        titleColor: c.text,
        // state diagrams
        stateBkg: c.fill, stateBorder: c.border, stateLabelColor: c.text,
        compositeBackground: c.composite, compositeTitleBackground: c.compositeTitle, compositeBorder: c.border2,
        altBackground: c.alt,
        transitionColor: c.line, transitionLabelColor: c.label,
        specialStateColor: c.special, innerEndBackground: c.special,
        // sequence diagrams
        actorBkg: c.fill, actorBorder: c.border, actorTextColor: c.text, actorLineColor: c.border,
        signalColor: c.signal, signalTextColor: c.label,
        labelBoxBkgColor: c.fill, labelBoxBorderColor: c.border, labelTextColor: c.text,
        activationBkgColor: c.activation, activationBorderColor: c.border,
        noteBkgColor: c.noteBg, noteTextColor: c.noteText, noteBorderColor: c.noteBorder,
        // pie
        pieStrokeColor: c.background, pieOuterStrokeColor: c.background, pieStrokeWidth: '2px',
        pieTitleTextColor: c.text, pieLegendTextColor: c.label, pieSectionTextColor: c.pieText,
        pie1: c.pie[0], pie2: c.pie[1], pie3: c.pie[2], pie4: c.pie[3], pie5: c.pie[4], pie6: c.pie[5],
      },
      flowchart: { curve: 'basis', htmlLabels: true },
    });
  }

  const mermaidCache = new Map(); // source → svg, so live reloads don't make the page jump
  let mermaidCounter = 0;

  async function renderMermaid(root, seq) {
    const blocks = [...root.querySelectorAll('.mermaid-block')];
    for (const b of blocks) {
      const svg = mermaidCache.get(b.dataset.src);
      if (svg) b.innerHTML = svg;
    }
    for (const b of blocks) {
      if (seq !== renderSeq) return;
      if (b.querySelector('svg')) continue;
      const src = b.dataset.src;
      const id = 'mmd-' + (++mermaidCounter);
      try {
        const { svg } = await mermaid.render(id, src);
        mermaidCache.set(src, svg);
        b.innerHTML = svg;
      } catch (e) {
        document.getElementById('d' + id)?.remove(); // mermaid leaves its scratch node behind on errors
        b.classList.add('has-error');
        b.innerHTML = `<div class="mermaid-error"><div class="err-title">Mermaid syntax error</div>` +
          `<pre class="err-msg">${escapeHtml(e?.message || e)}</pre><pre class="err-src">${escapeHtml(src)}</pre></div>`;
      }
    }
  }

  // ---------- local files (images / links relative to the .md) ----------
  let docDir = '';
  const hasScheme = (h) => /^[a-z][a-z0-9+.-]*:/i.test(h);
  function resolveLocal(href) {
    if (!href || href.startsWith('#') || hasScheme(href)) return null;
    const base = 'mdr://file' + docDir.split('/').map(encodeURIComponent).join('/') + '/';
    try { return new URL(href, base).href; } catch (_) { return null; }
  }
  function fixResources(root) {
    root.querySelectorAll('img[src], video[src], source[src]').forEach((el) => {
      const u = resolveLocal(el.getAttribute('src'));
      if (u) el.setAttribute('src', u);
    });
  }

  // ---------- outline ----------
  let headings = [];
  function buildToc(root) {
    headings = [...root.querySelectorAll('h1, h2, h3, h4')].filter((h) => h.id);
    const toc = $('#toc');
    if (!headings.length) { toc.innerHTML = '<li class="empty">No headings</li>'; return; }
    toc.innerHTML = headings.map((h) => {
      const clone = h.cloneNode(true);
      clone.querySelectorAll('.katex-mathml').forEach((n) => n.remove());
      return `<li class="lvl-${h.tagName[1]}"><a href="#${encodeURIComponent(h.id)}" data-id="${escapeHtml(h.id)}">${escapeHtml(clone.textContent.trim())}</a></li>`;
    }).join('');
    updateActive();
  }

  let activeId = null;
  function updateActive() {
    if (!headings.length) return;
    let current = headings[0];
    for (const h of headings) {
      if (h.getBoundingClientRect().top <= 90) current = h; else break;
    }
    if (current.id === activeId) return;
    activeId = current.id;
    const toc = $('#outline');
    toc.querySelectorAll('a.active').forEach((a) => a.classList.remove('active'));
    const link = toc.querySelector(`a[data-id="${CSS.escape(current.id)}"]`);
    if (!link) return;
    link.classList.add('active');
    const top = link.offsetTop, bottom = top + link.offsetHeight;
    if (top < toc.scrollTop + 40) toc.scrollTop = top - 40;
    else if (bottom > toc.scrollTop + toc.clientHeight - 60) toc.scrollTop = bottom - toc.clientHeight + 60;
  }
  let ticking = false;
  window.addEventListener('scroll', () => {
    if (ticking) return;
    ticking = true;
    requestAnimationFrame(() => { ticking = false; updateActive(); });
  }, { passive: true });

  function updateStats(text) {
    const words = (text.match(/[\p{L}\p{N}]+/gu) || []).length;
    $('#stats').textContent = `${words.toLocaleString()} words · ${Math.max(1, Math.round(words / 230))} min read`;
  }

  // ---------- render ----------
  let renderSeq = 0;
  let last = null;   // { text, dir } of the shown document, for re-rendering on a theme change
  async function render(text, dir, keepScroll) {
    last = { text, dir };
    const seq = ++renderSeq;
    const y = window.scrollY;
    docDir = dir || '';
    text = String(text).replace(/^﻿/, '');

    let front = '';
    const fm = text.match(/^---\r?\n([\s\S]*?)\r?\n(?:---|\.\.\.)[ \t]*(?:\r?\n|$)/);
    if (fm) {
      front = `<details class="frontmatter"><summary>Front matter</summary><pre>${escapeHtml(fm[1])}</pre></details>`;
      text = text.slice(fm[0].length);
    }

    let html;
    try { html = md.render(text); } catch (e) { html = `<pre class="render-error">${escapeHtml(e?.stack || e)}</pre>`; }
    const content = $('#content');
    content.innerHTML = front + html;
    fixResources(content);
    updateStats(text);
    activeId = null;
    window.scrollTo(0, keepScroll ? y : 0);
    buildToc(content);

    await renderMermaid(content, seq);
    if (seq !== renderSeq) return;
    if (keepScroll) window.scrollTo(0, y);
    activeId = null;
    updateActive();
  }

  // Only animate when the user toggles it, not when a window first opens.
  function setOutline(on, animate) {
    document.body.classList.toggle('animate', !!animate);
    document.body.classList.toggle('outline-open', !!on);
    activeId = null;
    updateActive();
  }

  // ---------- interaction ----------
  const overlay = $('#overlay');
  function openOverlay(svg) {
    const clone = svg.cloneNode(true);
    clone.removeAttribute('style');
    clone.setAttribute('width', '100%');
    clone.setAttribute('height', '100%');
    overlay.replaceChildren(clone);
    overlay.hidden = false;
  }
  overlay.addEventListener('click', () => { overlay.hidden = true; });
  // On narrow screens the outline is a drawer over the text; tapping outside closes it.
  $('#backdrop').addEventListener('click', () => setOutline(false, true));

  document.addEventListener('keydown', (e) => { if (e.key === 'Escape') overlay.hidden = true; });

  document.addEventListener('click', (e) => {
    const copy = e.target.closest('.copy-btn');
    if (copy) {
      const code = copy.closest('.code-block').querySelector('code').innerText;
      post({ type: 'copy', text: code });
      copy.textContent = 'Copied';
      setTimeout(() => { copy.textContent = 'Copy'; }, 1200);
      return;
    }
    const svg = e.target.closest('.mermaid-block svg');
    if (svg && !e.target.closest('a')) { openOverlay(svg); return; }

    const a = e.target.closest('a[href]');
    if (!a) return;
    const href = a.getAttribute('href');
    e.preventDefault();
    if (href.startsWith('#')) {
      if (narrow() && a.closest('#toc')) setOutline(false, true);
      const target = document.getElementById(decodeURIComponent(href.slice(1)));
      target?.scrollIntoView({ behavior: 'smooth', block: 'start' });
      return;
    }
    post({ type: 'open', href: resolveLocal(href) || href });
  });

  // The vertical scrollbar takes width on the right only, which would push the centred
  // column left. Mirror its width on the left (0 with macOS overlay scrollbars).
  function updateScrollbarOffset() {
    const sbw = Math.max(0, window.innerWidth - document.documentElement.clientWidth);
    document.documentElement.style.setProperty('--sbw', `${sbw}px`);
  }
  window.addEventListener('resize', updateScrollbarOffset);
  new ResizeObserver(updateScrollbarOffset).observe(document.body);

  // ---------- theme ----------
  // Swift sets data-theme on <html> before this script runs (a document-start user script),
  // so the first paint already has the right colours. Diagrams have their colours baked into
  // the SVG, so changing theme re-renders them.
  let theme = null;
  function applyTheme(name) {
    if (!MERMAID_THEMES[name]) name = 'dark';
    document.documentElement.dataset.theme = name;
    $('#hljs-dark').disabled = name !== 'dark';
    $('#hljs-light').disabled = name === 'dark';
    if (name === theme) return false;
    theme = name;
    initMermaid(name);
    mermaidCache.clear();
    return true;
  }
  function setTheme(name) {
    if (applyTheme(name) && last) render(last.text, last.dir, true);
  }
  applyTheme(document.documentElement.dataset.theme || 'dark');

  // Room for the native title bar, which overlays the page and auto-hides.
  function setTopInset(px) {
    document.documentElement.style.setProperty('--top-inset', `${px}px`);
  }

  window.MDR = { render, setOutline, setTopInset, setTheme };
  post({ type: 'ready' });
})();
