/**
 * Export ONE TURN (the user message plus the assistant reply it belongs to)
 * as a standalone HTML file, text and rendered cards together.
 *
 * The button registers into the official slot
 * `conversation.chat.assistant-actions` (the same row that hosts the copy
 * button), and the turn is scoped by the `data-turn-tail` marker each turn
 * carries. Cards live in sandboxed iframes, so their DOM is unreadable — but
 * an iframe keeps its source in the `srcdoc` attribute, which cloneNode
 * copies, so the export needs no cross-document access. Charts that rely on
 * the local ECharts route are inlined so the file works offline.
 */
window.__ModuleLoader__.load({
  id: 'dsh-export-page',
  factory(require) {
    const React = require('react');
    const h = React.createElement;
    const UI_ATTR = 'data-dsh-export-ui';
    const SLOT = 'conversation.chat.assistant-actions';
    // `g`：同一张卡片里可能引用多次 echarts，必须全部替换，只换第一个会留下失效的外链。
    const SCRIPT_SRC = /<script[^>]*src=["'][^"']*echarts[^"']*["'][^>]*>\s*<\/script>/gi;

    function collectCss() {
      let out = '';
      for (const sheet of Array.from(document.styleSheets)) {
        let rules = null;
        try { rules = sheet.cssRules; } catch { continue; }
        if (!rules) continue;
        for (const rule of Array.from(rules)) out += rule.cssText + '\n';
      }
      return out;
    }

    /**
     * 只有真正拿到非空 JS 才写缓存：`dsh-visual-reply` 没装时
     * `/dsh-visual-reply/echarts.min.js` 会被 SPA 兜底成 index.html（200 + text/html），
     * 若把这种结果缓存下来，装上插件后当前页面也永远不会再重试。
     */
    let echartsCache = null;
    async function echartsSource() {
      if (echartsCache !== null) return echartsCache;
      try {
        const res = await fetch('/dsh-visual-reply/echarts.min.js', { cache: 'force-cache' });
        if (!res.ok) return '';
        const type = (res.headers.get('content-type') || '').toLowerCase();
        if (type.includes('text/html')) return '';
        const text = await res.text();
        if (!text.trim()) return '';
        echartsCache = text;
        return echartsCache;
      } catch {
        return '';
      }
    }

    const ICON_SPRITE_HIDDEN = 'position:absolute;width:0;height:0;overflow:hidden';

    /**
     * 宿主的图标集是挂在文档里的 `<body data-dsh-icon-sprite>`（内含 <symbol>），
     * 动作条图标靠 `<use href="#id">` 引用它。导出页没有这份 DOM，`<use>` 就画不出字形，
     * 所以整块克隆一份塞到导出的 <body> 顶部，并强制保持隐藏不占位。
     */
    function collectIconSprite() {
      try {
        const sprite = document.querySelector('[data-dsh-icon-sprite]');
        if (!sprite) return '';
        const clone = sprite.cloneNode(true);
        clone.setAttribute('style', ICON_SPRITE_HIDDEN);
        clone.setAttribute('aria-hidden', 'true');
        return clone.outerHTML;
      } catch {
        return '';
      }
    }

    /** 以 data-turn-tail 为锚点，向前收集同一轮的兄弟节点。 */
    function collectTurn(node) {
      const tail = node.closest('[data-turn-tail]');
      if (!tail) return null;
      const parts = [];
      let prev = tail.previousElementSibling;
      while (prev && !prev.hasAttribute('data-turn-tail')) {
        parts.unshift(prev);
        prev = prev.previousElementSibling;
      }
      const wrap = document.createElement('div');
      for (const part of parts) wrap.appendChild(part.cloneNode(true));
      wrap.appendChild(tail.cloneNode(true));
      return wrap;
    }

    async function exportTurn(node) {
      const turnEl = collectTurn(node);
      if (!turnEl) throw new Error('找不到本轮的边界（data-turn-tail）');
      turnEl.querySelectorAll('[' + UI_ATTR + ']').forEach((n) => n.remove());

      const frames = Array.from(turnEl.querySelectorAll('iframe'));
      const echarts = frames.length ? await echartsSource() : '';
      let inlined = 0;
      for (const frame of frames) {
        const src = frame.getAttribute('srcdoc');
        if (!src) continue;
        // 用 search 而不是 test/replace 判存在：带 g 的正则 test 会推进 lastIndex，逐帧判断会漏。
        // 替换用函数形式：字符串替换会把 JS 源码里的 `$&`/`$'` 当成替换模式解释掉。
        if (echarts && src.search(SCRIPT_SRC) !== -1) {
          frame.setAttribute(
            'srcdoc',
            src.replace(SCRIPT_SRC, () => '<script>' + echarts.replace(/<\/script>/gi, '<\\/script>') + '</script>'),
          );
          inlined += 1;
        }
      }

      const sprite = collectIconSprite();

      const title = 'DSH 导出 ' + new Date().toISOString().slice(0, 16).replace('T', ' ');
      const html = [
        '<!doctype html>', '<html lang="zh-CN"><head><meta charset="utf-8">',
        '<meta name="viewport" content="width=device-width,initial-scale=1">',
        '<title>' + title + '</title>',
        '<style>' + collectCss() + '</style>',
        '<style>html,body{margin:0;padding:0;background:#f7f3ea}',
        '.dsh-export-wrap{max-width:1000px;margin:0 auto;padding:28px 20px 60px}',
        'body [data-conversation-scroll]{overflow:visible!important;height:auto!important;max-height:none!important}',
        '</style></head><body>',
        sprite,
        '<div class="dsh-export-wrap">',
        turnEl.innerHTML,
        '</div></body></html>',
      ].join('\n');

      const blob = new Blob([html], { type: 'text/html;charset=utf-8' });
      const url = URL.createObjectURL(blob);
      const a = document.createElement('a');
      a.href = url;
      a.download = 'dsh-turn-' + new Date().toISOString().replace(/[:.]/g, '-').slice(0, 19) + '.html';
      a.setAttribute(UI_ATTR, '');
      document.body.appendChild(a);
      a.click();
      a.remove();
      setTimeout(() => URL.revokeObjectURL(url), 5000);
      // 按 UTF-8 字节数算，`html.length` 数的是 UTF-16 码元，中文会明显偏小。
      return { bytes: new TextEncoder().encode(html).length, cards: frames.length, inlined };
    }

    /** 宿主的图标集以 <symbol> 形式挂在 <body data-dsh-icon-sprite> 里，优先直接借用它。 */
    const HOST_ICON_ID = 'download-outline';

    function hasHostIcon() {
      try {
        return Boolean(document.querySelector('[data-dsh-icon-sprite] symbol#' + HOST_ICON_ID))
          || Boolean(document.getElementById(HOST_ICON_ID));
      } catch { return false; }
    }

    /** 借用宿主图标时，字形、viewBox、描边粗细全部与动作条其它图标一致。 */
    function hostIcon(size) {
      return h('svg', {
        width: size, height: size, viewBox: '0 0 16 16',
        'aria-hidden': 'true', focusable: 'false', style: { display: 'block' },
      }, h('use', { href: '#' + HOST_ICON_ID, xlinkHref: '#' + HOST_ICON_ID }));
    }

    /** 兜底：宿主没有该图标时自己画（托盘 + 向下箭头，墨迹撑满画布）。 */
    function ownIcon(size, strokeWidth) {
      return h('svg', {
        width: size, height: size, viewBox: '0 0 16 16', fill: 'none',
        stroke: 'currentColor', strokeWidth,
        strokeLinecap: 'round', strokeLinejoin: 'round',
        'aria-hidden': 'true', focusable: 'false',
      }, [
        h('path', { key: 'tray', d: 'M3 11.1v2.4c0 .8.7 1.5 1.5 1.5h7c.8 0 1.5-.7 1.5-1.5v-2.4' }),
        h('path', { key: 'arrow', d: 'M8 1.7v8.7' }),
        h('path', { key: 'head', d: 'M4.6 7.1 8 10.5l3.4-3.4' }),
      ]);
    }

    /**
     * 跟随同一动作行里的兄弟图标：边长取其实测像素宽，
     * 描边按「它的像素粗细 × 本单位/像素比」换算，保证视觉一致。
     */
    function useSiblingIconMetrics(buttonRef) {
      const [m, setM] = React.useState({ size: 19, stroke: 1.45, box: 25, host: false });
      React.useEffect(() => {
        const btn = buttonRef.current;
        if (!btn || !btn.parentElement) return;
        const host = hasHostIcon();
        const peers = Array.from(btn.parentElement.querySelectorAll('svg'))
          .filter((svg) => !btn.contains(svg));
        if (!peers.length) { setM((prev) => ({ ...prev, host })); return; }

        let best = null;
        for (const peer of peers) {
          const rect = peer.getBoundingClientRect();
          if (!rect.width) continue;
          const vb = peer.getAttribute('viewBox');
          const vbw = vb ? parseFloat(vb.trim().split(/[\s,]+/)[2]) || 16 : 16;
          const attrStroke = parseFloat(peer.getAttribute('stroke-width') || '');
          let strokeUser = Number.isFinite(attrStroke) && attrStroke > 0 ? attrStroke : null;
          if (strokeUser === null) {
            try { strokeUser = parseFloat(getComputedStyle(peer).strokeWidth) || 1.5; } catch { strokeUser = 1.5; }
          }
          const thicknessPx = strokeUser * (rect.width / vbw);
          const candidate = { size: rect.width, thicknessPx };
          if (!best || candidate.size * candidate.thicknessPx > best.size * best.thicknessPx) best = candidate;
        }
        if (!best) return;

        const size = Math.max(18, Math.round(best.size));
        const stroke = Math.min(2.2, Math.max(1.2, best.thicknessPx * (16 / size)));
        setM({ size, stroke: Math.round(stroke * 100) / 100, box: size + 6, host });
      }, [buttonRef]);
      return m;
    }

    function ExportTurnAction() {
      const btnRef = React.useRef(null);
      const resetTimer = React.useRef(0);
      const { size, stroke, box, host } = useSiblingIconMetrics(btnRef);
      const [busy, setBusy] = React.useState(false);
      const [state, setState] = React.useState('idle');
      // 卸载（切换会话、按钮被重挂）时把待执行的复位 timer 清掉，避免对已卸载组件 setState。
      React.useEffect(() => () => {
        if (resetTimer.current) {
          clearTimeout(resetTimer.current);
          resetTimer.current = 0;
        }
      }, []);
      const title = state === 'done' ? '已导出' : state === 'error' ? '导出失败' : '导出这一轮（含卡片）为 HTML';
      const onClick = async (event) => {
        if (busy) return;
        setBusy(true);
        setState('busy');
        try {
          const r = await exportTurn(event.currentTarget);
          setState('done');
          console.log('[dsh-export-page]', r);
        } catch (err) {
          setState('error');
          console.error('[dsh-export-page] export failed', err);
        } finally {
          setBusy(false);
          if (resetTimer.current) clearTimeout(resetTimer.current);
          resetTimer.current = setTimeout(() => {
            resetTimer.current = 0;
            setState('idle');
          }, 2600);
        }
      };
      return h('button', {
        type: 'button',
        ref: btnRef,
        onClick,
        title,
        'aria-label': title,
        'data-slot-action': 'export-turn',
        disabled: busy,
        style: {
          display: 'inline-flex', alignItems: 'center', justifyContent: 'center',
          width: box + 'px', height: box + 'px', padding: 0,
          borderRadius: '6px', border: '0',
          background: 'transparent',
          color: state === 'error' ? 'var(--dsw-alias-state-error-primary, #c0392b)' : 'inherit',
          cursor: busy ? 'default' : 'pointer', opacity: busy ? 0.5 : 1,
          lineHeight: 0,
        },
      }, host ? hostIcon(size) : ownIcon(size, stroke));
    }

    return {
      inject: ['slots'],
      apply(ctx) {
        ctx.slots.inject(SLOT, () => ctx.slots.register({
          name: SLOT,
          id: 'export-turn',
          order: 5,
          locale: 'dsh-export-page',
        }, ExportTurnAction));
      },
    };
  },
});
