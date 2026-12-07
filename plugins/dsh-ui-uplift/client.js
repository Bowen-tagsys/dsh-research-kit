/**
 * Interface font uplift + Real-time tool status bar:
 * 1. Rescales the Host's interface font tokens (sidebar, tool card, button, settings).
 *    Conversation width / drag handle and page zoom remain untouched.
 * 2. Safely waits for document.body before mounting a lightweight floating status pill
 *    (because `immediately: true` runs while only <head> is ready).
 */
window.__ModuleLoader__.load({
  id: 'dsh-ui-uplift',
  factory() {
    const CSS = `/* dsh-ui-uplift —— 界面字号 token 放大 + 实时状态胶囊 + 文档预览 / CodeMirror 放大。
   本文件与 client.js 里 const CSS 字符串的内容逐字一致：运行时注入页面的是 client.js 那一份，
   这份只是可读副本（便于阅读与对照），改一处必须同步另一处。 */
:root{
  --dsh-ui-uplift: 1.35;
  --dsw-font-xxxs-11: calc(11px * var(--dsh-ui-uplift))/calc(14px * var(--dsh-ui-uplift)) var(--dsw-font-family);
  --dsw-font-xxxs-11-font-size: calc(11px * var(--dsh-ui-uplift));
  --dsw-font-xxxs-11-line-height: calc(14px * var(--dsh-ui-uplift));
  --dsw-font-xxxs-strong-11: 500 calc(11px * var(--dsh-ui-uplift))/calc(14px * var(--dsh-ui-uplift)) var(--dsw-font-family);
  --dsw-font-xxxs-strong-11-font-size: calc(11px * var(--dsh-ui-uplift));
  --dsw-font-xxxs-strong-11-line-height: calc(14px * var(--dsh-ui-uplift));
  --dsw-font-xxs-12: calc(12px * var(--dsh-ui-uplift))/calc(18px * var(--dsh-ui-uplift)) var(--dsw-font-family);
  --dsw-font-xxs-12-font-size: calc(12px * var(--dsh-ui-uplift));
  --dsw-font-xxs-12-line-height: calc(18px * var(--dsh-ui-uplift));
  --dsw-font-xxs-strong-12: 500 calc(12px * var(--dsh-ui-uplift))/calc(18px * var(--dsh-ui-uplift)) var(--dsw-font-family);
  --dsw-font-xxs-strong-12-font-size: calc(12px * var(--dsh-ui-uplift));
  --dsw-font-xxs-strong-12-line-height: calc(18px * var(--dsh-ui-uplift));
  --dsw-font-xs-13: calc(13px * var(--dsh-ui-uplift))/calc(20px * var(--dsh-ui-uplift)) var(--dsw-font-family);
  --dsw-font-xs-13-font-size: calc(13px * var(--dsh-ui-uplift));
  --dsw-font-xs-13-line-height: calc(20px * var(--dsh-ui-uplift));
  --dsw-font-xs-strong-13: 500 calc(13px * var(--dsh-ui-uplift))/calc(20px * var(--dsh-ui-uplift)) var(--dsw-font-family);
  --dsw-font-xs-strong-13-font-size: calc(13px * var(--dsh-ui-uplift));
  --dsw-font-xs-strong-13-line-height: calc(20px * var(--dsh-ui-uplift));
  --dsw-font-s-14: calc(14px * var(--dsh-ui-uplift))/calc(22px * var(--dsh-ui-uplift)) var(--dsw-font-family);
  --dsw-font-s-14-font-size: calc(14px * var(--dsh-ui-uplift));
  --dsw-font-s-14-line-height: calc(22px * var(--dsh-ui-uplift));
  --dsw-font-s-strong-14: 500 calc(14px * var(--dsh-ui-uplift))/calc(22px * var(--dsh-ui-uplift)) var(--dsw-font-family);
  --dsw-font-s-strong-14-font-size: calc(14px * var(--dsh-ui-uplift));
  --dsw-font-s-strong-14-line-height: calc(22px * var(--dsh-ui-uplift));
  --dsw-font-base-16: calc(16px * var(--dsh-ui-uplift))/calc(24px * var(--dsh-ui-uplift)) var(--dsw-font-family);
  --dsw-font-base-16-font-size: calc(16px * var(--dsh-ui-uplift));
  --dsw-font-base-16-line-height: calc(24px * var(--dsh-ui-uplift));
  --dsw-font-base-strong-16: 500 calc(16px * var(--dsh-ui-uplift))/calc(24px * var(--dsh-ui-uplift)) var(--dsw-font-family);
  --dsw-font-base-strong-16-font-size: calc(16px * var(--dsh-ui-uplift));
  --dsw-font-base-strong-16-line-height: calc(24px * var(--dsh-ui-uplift));
  --dsw-font-m-18: 500 calc(16px * var(--dsh-ui-uplift))/calc(28px * var(--dsh-ui-uplift)) var(--dsw-font-family);
  --dsw-font-m-18-font-size: calc(16px * var(--dsh-ui-uplift));
  --dsw-font-m-18-line-height: calc(28px * var(--dsh-ui-uplift));
  --dsw-font-l-20: 500 calc(20px * var(--dsh-ui-uplift))/calc(28px * var(--dsh-ui-uplift)) var(--dsw-font-family);
  --dsw-font-l-20-font-size: calc(20px * var(--dsh-ui-uplift));
  --dsw-font-l-20-line-height: calc(28px * var(--dsh-ui-uplift));
}

/* ── 实时状态胶囊 ──────────────────────────────────────────────────────── */
#dsh-live-status-pill{
  position: fixed;
  right: 22px;
  bottom: 20px;
  z-index: 2147482000;
  display: none;
  align-items: center;
  gap: 8px;
  max-width: 360px;
  padding: 7px 13px;
  border-radius: 999px;
  font-family: var(--dsw-font-family, -apple-system, BlinkMacSystemFont, sans-serif);
  font-size: 13px;
  line-height: 1.4;
  color: light-dark(#100c04, #fffef9);
  background: light-dark(rgba(252, 247, 236, 0.96), rgba(36, 31, 25, 0.96));
  border: 1px solid light-dark(#e7dac2, #3a3126);
  box-shadow: 0 4px 16px rgba(0, 0, 0, 0.14);
  backdrop-filter: blur(8px);
  pointer-events: none;
  transition: border-color 0.2s ease, color 0.2s ease;
}
#dsh-live-status-pill[data-warn="true"]{
  border-color: light-dark(#b5673a, #e3a676);
}
#dsh-live-status-pill .dsh-pill-dot{
  width: 8px;
  height: 8px;
  border-radius: 50%;
  flex: none;
  background: light-dark(#b5673a, #e3a676);
  animation: dsh-pill-pulse 1.2s ease-in-out infinite;
}
#dsh-live-status-pill .dsh-pill-text{
  overflow: hidden;
  text-overflow: ellipsis;
  white-space: nowrap;
}
@keyframes dsh-pill-pulse{
  0%, 100%{ opacity: 1; transform: scale(1); }
  50%{ opacity: 0.4; transform: scale(0.8); }
}

/* ── 右侧文档预览面板：字号在组件里写死 12/13px，这里单独放大 ──────────────
   只作用于 documentPreview 类（该面板由 @deepseek-ai/dsh-client-ui-sidebar-documentpreview
   通过 ctx.documentPreviews.register 渲染，类名包含 documentPreview）。
   正文容器既有 .markdown 也有 textBody 两种，选择器两条都保留，不能只挑一条。 */
[class*="documentPreview" i],
[class*="document-preview" i],
[data-slot*="documentPreview" i] {
  font-size: 20px !important;
  line-height: 1.7 !important;
}
[class*="documentPreview" i] pre,
[class*="documentPreview" i] code,
[class*="documentPreview" i] .markdown,
[class*="documentPreview" i] [class*="textBody" i] {
  font-size: 19.5px !important;
  line-height: 1.75 !important;
}

/* ── 右侧文件面板用的是 CodeMirror 6：字号在主题里写死，这里统一放大 ──────
   正文 18px、行号槽 15px，行高 1.45；会覆盖设置里的 codeFontSize。 */
.cm-editor .cm-content,
.cm-editor .cm-line {
  font-size: 18px !important;
  line-height: 1.45 !important;
}
.cm-editor .cm-gutters,
.cm-editor .cm-lineNumbers .cm-gutterElement {
  font-size: 15px !important;
  line-height: 1.45 !important;
}
`;

    function detectLiveState() {
      try {
        if (!document.body) return { active: false, label: '' };
        const stopBtn = document.querySelector(
          'button[aria-label*="Stop" i], button[aria-label*="停止"], button[title*="Stop" i], button[title*="停止"], [data-testid*="stop" i]'
        );
        const spinners = document.querySelectorAll(
          '[data-status="running"], [data-state="running"], [aria-busy="true"], .animate-spin'
        );
        const active = Boolean(stopBtn) || spinners.length > 0;
        if (!active) return { active: false, label: '' };

        let toolLabel = '';
        for (let i = spinners.length - 1; i >= 0; i -= 1) {
          const card = spinners[i].closest('[class*="tool"], [data-tool], details, [role="region"]');
          if (card) {
            const raw = (card.getAttribute('data-tool') || card.textContent || '').trim().replace(/\s+/g, ' ');
            if (raw) {
              toolLabel = raw.slice(0, 28);
              break;
            }
          }
        }
        return {
          active: true,
          label: toolLabel ? `运行中：${toolLabel}` : '生成 / 工具执行中',
        };
      } catch {
        return { active: false, label: '' };
      }
    }

    return {
      inject: [],
      apply(ctx) {
        ctx.effect(() => {
          let el = null;
          let pill = null;
          let observer = null;
          let timer = 0;
          let rafId = 0;
          let disposed = false;

          try {
            if (document.head) {
              el = document.createElement('style');
              el.setAttribute('data-dsh-ui-uplift', '');
              el.textContent = CSS;
              document.head.appendChild(el);
            }

            const mountBody = () => {
              if (disposed || !document.body) return;
              try {
                pill = document.createElement('div');
                pill.id = 'dsh-live-status-pill';
                pill.setAttribute('aria-live', 'polite');
                pill.innerHTML = '<span class="dsh-pill-dot"></span><span class="dsh-pill-text"></span>';
                document.body.appendChild(pill);

                const textEl = pill.querySelector('.dsh-pill-text');
                let startedAt = 0;
                let lastLabel = '';

                const refresh = () => {
                  if (disposed || !pill) return;
                  try {
                    const state = detectLiveState();
                    if (!state.active) {
                      startedAt = 0;
                      lastLabel = '';
                      pill.style.display = 'none';
                      pill.removeAttribute('data-warn');
                      return;
                    }
                    const now = Date.now();
                    if (!startedAt || (state.label && state.label !== lastLabel)) {
                      if (!startedAt) startedAt = now;
                      lastLabel = state.label;
                    }
                    const sec = Math.max(0, Math.floor((now - startedAt) / 1000));
                    pill.style.display = 'flex';
                    pill.setAttribute('data-warn', sec >= 15 ? 'true' : 'false');
                    const suffix = sec >= 60 ? ` · ${sec}s（耗时较长）` : ` · ${sec}s`;
                    if (textEl) textEl.textContent = `${state.label}${suffix}`;
                  } catch {
                    /* ignore */
                  }
                };

                const scheduleRefresh = () => {
                  if (rafId || disposed) return;
                  rafId = requestAnimationFrame(() => {
                    rafId = 0;
                    refresh();
                  });
                };

                observer = new MutationObserver(scheduleRefresh);
                observer.observe(document.body, {
                  childList: true,
                  subtree: true,
                  attributes: true,
                  attributeFilter: ['data-status', 'data-state', 'aria-busy', 'disabled'],
                });
                timer = setInterval(refresh, 1000);
                refresh();
              } catch (err) {
                console.error('[dsh-ui-uplift] mountBody failed', err);
              }
            };

            if (document.body) {
              mountBody();
            } else {
              window.addEventListener('DOMContentLoaded', mountBody, { once: true });
            }
          } catch (err) {
            console.error('[dsh-ui-uplift] apply failed', err);
          }

          return () => {
            disposed = true;
            try {
              if (timer) clearInterval(timer);
              if (rafId) cancelAnimationFrame(rafId);
              if (observer) observer.disconnect();
              if (pill) pill.remove();
              if (el) el.remove();
            } catch {
              /* ignore */
            }
          };
        });
      },
    };
  },
});
