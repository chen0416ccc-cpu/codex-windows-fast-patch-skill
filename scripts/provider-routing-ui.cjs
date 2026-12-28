'use strict';

// This function is embedded in both Desktop entry points. Isolate controls from
// the webview's form reset, while inheriting the user's font and light/dark mode.
function createRoutingView(request) {
  const context = typeof createContextUI === 'function' ? createContextUI(request) : null;
  const css = `
:host{display:block;min-width:0;max-width:100%;color-scheme:inherit}
*,*::before,*::after{box-sizing:border-box}
[hidden]{display:none!important}
.panel,.dialog,.tip,.popup{
 --fg:light-dark(#19191b,#f5f5f6);--muted:light-dark(#646467,#adadb1);
 --border:light-dark(#0000001a,#ffffff1a);--line:light-dark(#00000010,#ffffff12);
 --hover:light-dark(#0000000b,#ffffff0f);--selected:light-dark(#eaf3ff,#243548);
 --accent:light-dark(#066aca,#83bdff);--surface:light-dark(#fff,#222325);
 --shade:0 10px 36px #0002,0 2px 8px #0000000a;
 font:inherit;font-size:14px;line-height:1.42;color:var(--fg);text-align:start;
 letter-spacing:normal;-webkit-app-region:no-drag;user-select:none;
}
button,input{font:inherit;line-height:inherit;letter-spacing:inherit;color:inherit;min-width:0;box-shadow:none;border:0;background:none;padding:0;margin:0;appearance:none}
button{display:inline-flex;align-items:center;justify-content:center;gap:7px;cursor:pointer;transition:background-color .12s,border-color .12s,color .12s}
button:focus-visible,input:focus-visible{outline:2px solid var(--accent);outline-offset:2px}
button:disabled{cursor:default;opacity:.5}
button:active:not(:disabled){filter:brightness(.94)}
svg{flex:none;display:block}
.inline,.status,.head,.row,.selected,.actions,.divider,.search{display:flex;align-items:center;min-width:0}
h3,strong{margin:0;font-size:inherit;font-weight:600;line-height:1.42}
.panel{width:100%;container-type:inline-size}
.row,.head{justify-content:space-between;gap:16px}
.panel .head{min-height:43px;padding:0 0 10px}
.panel .row{min-height:61px;border-top:1px solid var(--border);padding:10px 0}
.row>.inline{flex-shrink:0}
.label{margin-left:12px;cursor:pointer}.row:has(button:disabled) .label{cursor:default}
.help{margin-left:3px}
.iconBtn{color:var(--muted);flex:none;width:25px;height:25px;border-radius:50%}
.iconBtn:hover,.iconBtn[aria-expanded=true],.minor:hover:not(:disabled){background:var(--hover);color:var(--fg)}
.minor,.neutral,.primary{font-size:13px;font-weight:500;min-height:30px;border-radius:9px;padding:4px 9px}
.minor{color:var(--muted);gap:6px}
.reset{padding-right:4px}
.reset:disabled{opacity:.76}
.status{gap:12px}
.muted,.sub,.mode,.exceptions,.detail,.divider,.desc,.empty,.note{font-size:13px;color:var(--muted)}
.status:has([aria-checked=true]) .mode{color:var(--accent)}
.exceptions{padding-right:12px;border-right:1px solid var(--border)}
.picker{max-width:53%;gap:8px;min-height:34px;border:1px solid var(--border);border-radius:10px;padding:5px 10px 5px 12px;background:light-dark(#00000003,#ffffff05)}
.picker:hover:not(:disabled),.picker[aria-expanded=true],.neutral:hover{background:var(--hover);border-color:light-dark(#0003,#fff3)}
.picker svg{color:var(--muted);margin-left:4px}
.name,.sub,.detail{white-space:nowrap;overflow:hidden;text-overflow:ellipsis;min-width:0}
.name{font-weight:500}
.picker .name,.selected .name{max-width:60%;flex-shrink:0}
.picker .name:only-of-type{max-width:none}
.toggle{width:38px;height:22px;flex:none;display:block;position:relative;border-radius:99px;background:light-dark(#b3b4b8,#616267);box-shadow:inset 0 0 0 1px #0000000a}
.thumb{display:block;position:absolute;inset:3px auto auto 3px;width:16px;height:16px;border-radius:50%;background:white;box-shadow:0 1px 3px #0003;transition:transform .16s ease}
.toggle[aria-checked=true]{background:light-dark(#1476e7,#3389f5)}
.toggle[aria-checked=true] .thumb{transform:translateX(16px)}
.toggle:hover:not(:disabled){filter:brightness(1.1)}
.popup,.tip{position:fixed;inset:auto;margin:0;overflow:auto;overscroll-behavior:contain}
.popup,.dialog{background:var(--surface);border:1px solid var(--border);box-shadow:var(--shade);outline:none}
.popup{width:min(340px,calc(100vw - 16px));border-radius:15px;padding:6px}
.tip{background:light-dark(#252526,#343538);color:#fff;box-shadow:0 3px 15px #0002;border:1px solid #ffffff17;padding:10px 13px;border-radius:11px;
 font-size:13px;line-height:1.6;max-width:min(280px,calc(100vw - 16px));pointer-events:none;overflow-wrap:anywhere}
.dialog{border-radius:20px;padding:18px 14px 14px;margin:auto;width:min(410px,calc(100vw - 28px));max-height:min(690px,calc(100dvh - 36px));box-shadow:0 24px 85px #0004;overflow:auto;overscroll-behavior:contain}
.dialog::backdrop{background:#0006}
.dialog[open],.popup:popover-open,.providerList{display:flex;flex-direction:column;min-height:0}
.dialog .head{padding:0 5px 0 8px}
.dialog h3{font-size:17px}
.dismiss{width:29px;height:29px}
.selected{gap:8px;padding:9px 8px 15px;border-bottom:1px solid var(--border);margin-bottom:7px}
.selected .muted{flex-shrink:0}
.defaults{flex:none}
.divider{padding:10px 8px 5px;margin-top:7px;border-top:1px solid var(--border);font-weight:500}
.choices{min-height:0;overflow:auto;overscroll-behavior:contain;scrollbar-width:thin;scrollbar-color:light-dark(#0002,#fff3) transparent}
.defaultChoices .choices{max-height:337px}
.providerList{min-height:74px}
.providerList .choices{max-height:282px}
.option{width:100%;padding:9px 12px;gap:12px;border-radius:10px;display:flex;justify-content:flex-start;text-align:left;scroll-margin:4px}
.option:focus-visible{outline-offset:-2px}
.choiceLine{display:flex;align-items:center;min-width:0}
.choiceLine>.option{width:auto;min-width:0;flex:1}
.limitButton{flex:none;min-width:30px;min-height:30px;border-radius:8px;padding-inline:5px;margin-right:4px;color:var(--muted);font-size:12px;gap:4px}
.limitButton:hover{color:var(--fg);background:var(--hover)}
.option:hover:not(:disabled){background:var(--hover)}
.option[aria-pressed=true]{background:var(--selected)}
.option[aria-pressed=true] svg{color:var(--accent)}
.option[aria-pressed=true] .name{font-weight:600}
.optionText{display:flex;min-width:0;flex:1;flex-direction:column;gap:1px}
.detail{font-size:12px}
.search{gap:8px;flex:none;background:var(--hover);border:1px solid transparent;border-radius:9px;color:var(--muted);padding:7px 10px;margin:3px 3px 6px}
.search:focus-within{border-color:var(--accent)}
.query{flex:1;width:100%;outline:none!important;font-size:13px;color:var(--fg)}
.query::placeholder{color:var(--muted)}
.empty{padding:20px;text-align:center}
.note:empty{display:none}
.note{padding:6px 8px;overflow-wrap:anywhere}
.note[role=alert]{color:light-dark(#b52a20,#ff968e)}
.confirm{padding:16px;gap:8px}
.desc{line-height:1.65}
.actions{justify-content:flex-end;gap:7px;margin-top:6px}
.neutral,.primary{padding-inline:15px;border-radius:99px}
.neutral{border:1px solid var(--border)}
.primary{background:var(--fg);color:var(--surface)}
@container (max-width:500px){
 .panel .row{gap:6px;flex-wrap:wrap}
 .row .inline>svg{display:none}
 .label{margin-left:0}
 .picker{max-width:100%}
 .status,.picker{margin-left:auto}
 .panel .head{gap:2px;flex-wrap:wrap}
 .status{gap:7px}
}
@media (max-height:530px){.dialog[open],.popup:popover-open,.providerList{display:block}.providerList .choices{max-height:none}}
@media (prefers-reduced-motion:reduce){*{transition:none!important}}
@media (forced-colors:active){.toggle{border:1px solid ButtonText}.thumb{background:ButtonText}.option[aria-pressed=true]{outline:1px solid Highlight;outline-offset:-1px}}
`;
  const paths = {
    swap: 'M3.5 7.5h17m-4.5-4.5 4.5 4.5-4.5 4.5M20.5 16.5h-17M8 12l-4.5 4.5L8 21',
    stack: 'M2.5 7 12 2.5 21.5 7 12 11.5 2.5 7ZM2.5 12 12 16.5 21.5 12M2.5 17 12 21.5 21.5 17',
    restore: 'M3 4v6h6M3 10a9 9 0 1 1 2.4 8',
    help: 'M22 12a10 10 0 1 1-20 0 10 10 0 1 1 20 0ZM9 9a3 3 0 1 1 4.2 2.8c-1.1.5-1.2 1-1.2 2M12 17h.01',
    close: 'M6 6l12 12M6 18 18 6',
    check: 'M4.5 12.5 10 18 20 6.5',
    down: 'm6 9 6 6 6-6',
    search: 'M18 10.5a7.5 7.5 0 1 1-15 0 7.5 7.5 0 1 1 15 0ZM16 16l5 5',
    server: 'M5.5 3.5h13l3 7v4a2 2 0 0 1-2 2h-15a2 2 0 0 1-2-2v-4l3-7ZM2.5 10.5h19M6 13.5h2M12 16.5v4M7 20.5h10',
    link: 'M10 13a5 5 0 0 0 7 .5l3-3a5 5 0 0 0-7-7l-2 2M14 11a5 5 0 0 0-7-.5l-3 3a5 5 0 0 0 7 7l2-2',
    lock: 'M5 10h14v11H5zM8 10V7a4 4 0 0 1 8 0v3M12 14v3'
  };
  function node(tag, cls, label) {
    const el = document.createElement(tag);
    if (cls) el.className = cls;
    if (label != null) el.textContent = label;
    return el;
  }
  function icon(name, size = 18) {
    const svg = document.createElementNS('http://www.w3.org/2000/svg', 'svg');
    const path = document.createElementNS(svg.namespaceURI, 'path');
    for (const [k, v] of Object.entries({ width: size, height: size, viewBox: '0 0 24 24', fill: 'none',
      stroke: 'currentColor', 'stroke-width': name === 'check' ? 2.3 : 1.75, 'stroke-linecap': 'round',
      'stroke-linejoin': 'round', 'aria-hidden': true })) svg.setAttribute(k, v);
    path.setAttribute('d', paths[name]);
    svg.append(path);
    return svg;
  }
  function button(cls, label, fn) {
    const el = node('button', cls);
    el.type = 'button';
    el.setAttribute('aria-label', label);
    el.addEventListener('click', fn);
    return el;
  }
  function describe(providers, id) {
    const p = providers.find(x => x.id === id);
    if (!p) return { name: id || '未选择', detail: '不可用', full: (id || '未选择') + ' · 不可用', missing: true };
    const match = providers.filter(x => x.name.toLowerCase() === p.name.toLowerCase() && x.host === p.host);
    const host = p.host || (id === 'openai' ? '内置提供商' : '');
    const detail = [host, (match.length > 1 || !host) && id !== host ? id : ''].filter(Boolean).join(' · ');
    return { name: p.name, detail, full: [p.name, detail].filter(Boolean).join(' · ') };
  }
  function mount(host, props) {
    const { rpc, threadId, refresh } = props;
    const single = !!threadId;
    const root = host.shadowRoot || host.attachShadow({ mode: 'open' });
    const style = node('style', '', css);
    const wrap = node(single ? 'dialog' : 'section', single ? 'dialog' : 'panel');
    wrap.setAttribute('aria-label', single ? '切换会话提供商' : '会话提供商');
    root.replaceChildren(style, wrap);
    const listeners = new AbortController();
    const options = { signal: listeners.signal };
    let data, disposed = false, busy = false, pop = null, anchor = null, tip = null, helpFor = null, pinned = false;
    let serial = 0;
    function dismissHelp() {
      if (helpFor) helpFor.setAttribute('aria-expanded', 'false');
      tip?.remove();
      helpFor = tip = null;
      pinned = false;
    }
    function dismiss(refocus = false) {
      const previous = anchor;
      if (previous) previous.setAttribute('aria-expanded', 'false');
      pop?.remove();
      pop = anchor = null;
      if (refocus) previous?.focus({ preventScroll: true });
    }
    function dispose() {
      if (disposed) return;
      disposed = true;
      listeners.abort();
      dismissHelp();
      dismiss();
      if (single) {
        if (wrap.open) wrap.close();
        host.remove();
      } else root.replaceChildren();
    }
    function place(el, target, center) {
      const rect = target.getBoundingClientRect();
      const vw = window.innerWidth, vh = window.innerHeight;
      const below = Math.max(0, vh - rect.bottom - 8), above = Math.max(0, rect.top - 8);
      // A popover can report a zero or stale height during the same task as
      // showPopover(). Use its scroll height as the natural size, then measure
      // again after applying the available height. This keeps a bottom anchored
      // picker inside the viewport when the webview lays out asynchronously.
      const natural = Math.max(el.offsetHeight, el.scrollHeight);
      const topSide = above > below && natural > below;
      const available = Math.max(64, Math.min(vh - 16, topSide ? above : below));
      el.style.maxHeight = available + 'px';
      const height = Math.min(Math.max(el.offsetHeight, el.scrollHeight), available);
      const width = el.offsetWidth;
      const x = center ? (rect.left + rect.right - width) / 2 : rect.right - width;
      const y = topSide ? rect.top - height - 7 : rect.bottom + 7;
      el.style.left = Math.max(8, Math.min(vw - width - 8, x)) + 'px';
      el.style.top = Math.max(8, Math.min(vh - height - 8, y)) + 'px';
    }
    function settle(el, target, center) {
      place(el, target, center);
      // Chromium can finish top-layer and shadow-root layout after the click
      // task. Reposition once with final dimensions so the menu is not clipped
      // at the bottom on the first open.
      requestAnimationFrame(() => {
        if (el.isConnected && (el === pop || el === tip)) place(el, target, center);
      });
    }
    function help(label, text) {
      const b = button('iconBtn help', label + '说明', () => {
        if (helpFor === b && pinned) return dismissHelp();
        show();
        pinned = true;
      });
      b.setAttribute('aria-description', text);
      b.setAttribute('aria-expanded', 'false');
      b.append(icon('help', 16));
      function show() {
        if (helpFor === b) return;
        dismiss();
        dismissHelp();
        helpFor = b;
        b.setAttribute('aria-expanded', 'true');
        tip = node('div', 'tip', text);
        tip.setAttribute('role', 'tooltip');
        tip.popover = 'manual';
        wrap.append(tip);
        tip.showPopover();
        settle(tip, b, true);
      }
      b.onpointerenter = e => { if (e.pointerType !== 'touch') show(); };
      b.onfocus = () => { if (b.matches(':focus-visible')) show(); };
      b.onpointerleave = () => { if (helpFor === b && !pinned) dismissHelp(); };
      b.onblur = () => { if (helpFor === b) dismissHelp(); };
      return b;
    }
    function popup(trigger, label, cls) {
      const same = trigger === anchor;
      dismiss();
      dismissHelp();
      if (same) return null;
      anchor = trigger;
      anchor.setAttribute('aria-expanded', 'true');
      pop = node('div', 'popup ' + cls);
      pop.setAttribute('role', 'dialog');
      pop.setAttribute('aria-label', label);
      pop.popover = 'manual';
      wrap.append(pop);
      return pop;
    }
    const outside = e => {
      const path = e.composedPath();
      if (tip && !path.includes(tip) && !path.includes(helpFor)) dismissHelp();
      if (pop && !path.includes(pop) && !path.includes(anchor)) dismiss();
    };
    document.addEventListener('pointerdown', outside, { ...options, capture: true });
    document.addEventListener('focusin', outside, options);
    root.addEventListener('keydown', e => {
      if (e.key !== 'Escape') return;
      if (tip) dismissHelp();
      else if (pop) dismiss(true);
      else if (single && !busy) dispose();
      else return;
      e.preventDefault();
      e.stopPropagation();
    }, options);
    const reposition = () => {
      if (tip) place(tip, helpFor, true);
      if (pop) place(pop, anchor, false);
    };
    window.addEventListener('resize', reposition, options);
    window.addEventListener('scroll', reposition, { ...options, capture: true });
    if (single) {
      wrap.addEventListener('cancel', e => { e.preventDefault(); if (!busy) dispose(); });
      wrap.addEventListener('click', e => {
        if (e.target !== wrap || busy) return;
        const r = wrap.getBoundingClientRect();
        if (e.clientX < r.left || e.clientX > r.right || e.clientY < r.top || e.clientY > r.bottom) dispose();
      });
      wrap.addEventListener('close', dispose, { once: true });
    }
    const note = node('div', 'note');
    note.setAttribute('role', 'status');
    const privacy = '续聊所需的历史和项目上下文可能发给新提供商。';
    const info = id => describe(data.providers, id);
    const blocked = () => props.managed || data?.managed;
    function showError(e, retry = false) {
      if (disposed) return;
      note.setAttribute('role', 'alert');
      note.replaceChildren(node('span', '', e?.message || '操作失败，请重试。'));
      if (retry) {
        const b = button('minor', '重试', load);
        b.textContent = '重试';
        note.append(b);
      }
    }
    function setBusy(value) {
      busy = value;
      wrap.setAttribute('aria-busy', String(value));
      for (const ctrl of wrap.querySelectorAll('button:not(.help):not(.dismiss),input')) {
        if (value && !ctrl.disabled) { ctrl.disabled = true; ctrl.dataset.busy = '1'; }
        else if (!value && ctrl.dataset.busy) { ctrl.disabled = false; delete ctrl.dataset.busy; }
      }
    }
    async function save(command, focus) {
      if (busy || disposed || blocked()) return;
      const keyboard = root.activeElement?.matches(':focus-visible') && root.activeElement?.tagName === 'BUTTON';
      dismissHelp();
      dismiss();
      note.textContent = '';
      setBusy(true);
      ++serial;
      try {
        const result = await request(rpc, command);
        if (disposed) return;
        if (single) return dispose();
        data = result;
        setBusy(false);
        render();
        if (result.syncErrors) note.textContent = '部分会话未切换，请在对应会话的提供商菜单中查看或重试。';
        if (focus && keyboard) wrap.querySelector(focus)?.focus({ preventScroll: true });
        if (command.op === 'default' && refresh) {
          try { await refresh(); } catch { showError(Error('默认提供商已更新。重新打开设置可刷新上方列表。')); }
        }
      } catch (e) { showError(e); }
      finally { if (!disposed) setBusy(false); }
    }
    function option(label, detail, active, action, glyph, id) {
      const b = button('option', [label, detail].filter(Boolean).join(' · '), action);
      b.setAttribute('aria-pressed', String(active));
      b.title = [label, detail, id && !detail?.includes(id) ? id : ''].filter(Boolean).join(' · ');
      const t = node('span', 'optionText');
      t.append(node('span', 'name', label));
      if (detail) t.append(node('span', 'detail', detail));
      b.append(icon(glyph, 18), t);
      if (active) b.append(icon('check', 18));
      b.disabled = !!blocked();
      return b;
    }
    function picker(parent, standalone) {
      const selectable = data.providers;
      const list = node('div', 'choices');
      list.setAttribute('role', 'group');
      list.setAttribute('aria-label', standalone ? '单独指定' : '默认提供商');
      const empty = node('div', 'empty', '没有匹配的提供商');
      const query = node('input', 'query');
      query.type = 'search';
      query.placeholder = '搜索名称、域名或 ID';
      query.setAttribute('aria-label', '搜索提供商');
      query.disabled = !!blocked();
      const search = node('label', 'search');
      search.append(icon('search', 16), query);
      if (selectable.length > 5) parent.append(search);
      const items = selectable.map(p => {
        const { name, detail } = info(p.id);
        const checked = standalone ? data.route?.mode === 'fixed' && data.route.provider === p.id : p.id === data.defaultId;
        const item = option(name, detail, checked, () => {
          if (checked) return standalone ? dispose() : dismiss(true);
          return save(standalone ? { op: 'route', threadId, mode: 'fixed', provider: p.id } :
            { op: 'default', provider: p.id }, '.picker');
        }, 'server', p.id);
        const line = node('div', 'choiceLine');
        line.append(item);
        if (context) line.append(context.pickerButton(p, rpc, () => single ? dispose() : dismiss(true), !!blocked()));
        list.append(line);
        return { line, item, key: [name, detail, p.id].join(' ').toLowerCase() };
      });
      list.append(empty);
      parent.append(list);
      function filter() {
        const term = query.value.toLowerCase().trim();
        for (const { key, item, line } of items) line.hidden = item.hidden = !key.includes(term);
        empty.hidden = items.some(({ item }) => !item.hidden);
        if (pop) place(pop, anchor, false);
      }
      query.oninput = filter;
      filter();
      parent.addEventListener('keydown', e => {
        if (!['ArrowDown', 'ArrowUp', 'Home', 'End', 'Enter'].includes(e.key)) return;
        if (root.activeElement === query && (e.key === 'Home' || e.key === 'End')) return;
        const available = Array.from(parent.querySelectorAll('.option:not([hidden]):not(:disabled)'));
        if (!available.length) return;
        const idx = available.indexOf(root.activeElement);
        if (e.key === 'Enter') { if (root.activeElement === query) { e.preventDefault(); list.querySelector('.option:not([hidden]):not(:disabled)')?.click(); } return; }
        e.preventDefault();
        const next = e.key === 'Home' ? 0 : e.key === 'End' ? available.length - 1 :
          e.key === 'ArrowDown' ? (idx + 1) % available.length : idx <= 0 ? available.length - 1 : idx - 1;
        available[next].focus();
      });
      return () => {
        const current = parent.querySelector('.option[aria-pressed="true"]');
        current?.scrollIntoView({ block: 'nearest' });
        (search.isConnected ? query : current || list.querySelector('.option'))?.focus({ preventScroll: true });
      };
    }
    function settings() {
      const header = node('div', 'head');
      const reset = button('minor reset', '恢复原有绑定', () => {
        if (busy) return;
        const box = popup(reset, '恢复原有绑定', 'confirm');
        if (!box) return;
        const actions = node('div', 'actions');
        const cancel = button('neutral', '取消', () => dismiss(true));
        cancel.textContent = '取消';
        const yes = button('primary', '确认恢复', () => save({ op: 'restoreAll' }, '.toggle'));
        yes.textContent = '恢复';
        actions.append(cancel, yes);
        box.append(node('strong', '', '恢复原有绑定？'), node('div', 'desc',
          '关闭统一设置，清除' + (data.exceptionCount ? ' ' + data.exceptionCount + ' 条会话的' : '所有') +
          '单独指定。普通会话恢复原提供商，侧边聊天重新跟随主会话。默认提供商不变。'), actions);
        box.showPopover();
        settle(box, reset, false);
        cancel.focus({ preventScroll: true });
      });
      reset.append(icon('restore', 15), '恢复原有绑定');
      reset.setAttribute('aria-haspopup', 'dialog');
      reset.setAttribute('aria-expanded', 'false');
      reset.disabled = !!blocked() || !(data?.follow || data?.exceptionCount);
      const actions = node('div', 'inline');
      actions.append(reset, help('恢复原有绑定', '关闭统一设置并清除所有单独指定。普通会话恢复原提供商，侧边聊天重新跟随主会话。默认提供商不变。'));
      header.append(node('h3', '', '会话提供商'), actions);
      wrap.append(header);
      const row = (glyph, label, text) => {
        const r = node('div', 'row'), title = node('div', 'inline');
        const caption = node('label', 'label', label);
        caption.htmlFor = glyph;
        title.append(icon(glyph, 18), caption, help(label, text));
        r.append(title);
        wrap.append(r);
        return r;
      };
      const quick = row('swap', '快速切换默认提供商',
        '无需重启。新会话使用新默认值。跟随默认的会话和侧聊，已打开的立即切换，任务中的结束后切换，未打开的下次使用时切换。' + privacy);
      const active = data && info(data.defaultId);
      const pick = button('picker', '快速切换默认提供商' + (active ? '，当前为 ' + active.full : ''), () => {
        const box = popup(pick, '选择默认提供商', 'defaultChoices');
        if (!box) return;
        const init = picker(box, false);
        box.showPopover();
        settle(box, pick, false);
        init();
      });
      pick.id = 'swap';
      pick.setAttribute('aria-haspopup', 'dialog');
      pick.setAttribute('aria-expanded', 'false');
      pick.disabled = !data || !!blocked();
      if (active) {
        pick.title = active.full + ' · ' + data.defaultId;
        pick.append(node('span', 'name', active.name));
        if (active.detail) pick.append(node('span', 'sub', active.detail));
      } else pick.append('读取中…');
      pick.append(icon('down', 16));
      quick.append(pick);
      const unified = row('stack', '统一使用默认提供商',
        '开启后，未单独指定的普通会话跟随默认提供商。已打开的立即切换，任务中的结束后切换，未打开的下次使用时切换。关闭后各用原提供商。侧边聊天默认跟随主会话，也可右键选择跟随默认提供商或固定到某一家。' + privacy);
      const status = node('div', 'status');
      if (data?.exceptionCount) {
        status.append(node('span', 'exceptions', data.exceptionCount + ' 条单独指定'));
      }
      const toggle = button('toggle', '统一使用默认提供商', () => save({ op: 'policy', follow: !data.follow }, '.toggle'));
      toggle.id = 'stack';
      toggle.setAttribute('role', 'switch');
      toggle.setAttribute('aria-checked', String(!!data?.follow));
      toggle.disabled = !data || !!blocked();
      toggle.append(node('span', 'thumb'));
      status.append(node('span', 'mode', !data ? '' : data.follow ? '已统一' : '各自使用'), toggle);
      unified.append(status);
    }
    function thread() {
      const header = node('div', 'head');
      const title = node('div', 'inline');
      title.append(node('h3', '', '会话提供商'), help('会话提供商',
        '点选一家，只更改此会话。选择第一项可取消单独指定。已开始的任务会继续运行。' + privacy));
      const close = button('iconBtn dismiss', '关闭', () => { if (!busy) dispose(); });
      close.append(icon('close', 17));
      header.append(title, close);
      wrap.append(header);
      if (!data) return;
      const original = data.route?.original || data.current;
      const target = data.effectiveId || data.current;
      const mode = data.route?.mode || 'inherit';
      const current = info(target);
      const summary = node('div', 'selected');
      const summaryLabel = data.active && data.current !== target ? '任务结束后使用' : '下次使用';
      summary.append(node('span', 'muted', summaryLabel), node('span', 'name', current.name));
      if (current.detail) summary.append(node('span', 'sub', current.detail));
      summary.title = current.full + ' · ' + target;
      wrap.append(summary);
      const defaults = node('div', 'defaults');
      const followId = data.follow ? data.defaultId : original;
      const isAuto = mode === 'inherit';
      const auto = option(data.follow ? '跟随默认提供商' : mode === 'original' ? '取消单独指定' : '使用原提供商', info(followId).full,
        isAuto, () => mode === 'inherit' ? dispose() : save({ op: 'route', threadId, mode: 'inherit' }),
        data.follow ? 'link' : 'restore');
      if (info(followId).missing) auto.disabled = true;
      defaults.append(auto);
      if (data.follow || mode === 'original') {
        const orig = option('固定到原提供商', info(original).full, mode === 'original',
          () => mode === 'original' ? dispose() : save({ op: 'route', threadId, mode: 'original' }), 'restore');
        if (info(original).missing) orig.disabled = true;
        defaults.append(orig);
      }
      wrap.append(defaults);
      const divider = node('div', 'divider');
      divider.append(node('span', '', '单独指定'), help('单独指定',
        '指定后，这条会话始终用你选的提供商。切换默认提供商或关闭统一设置，都不会改变它。'));
      wrap.append(divider);
      const choices = node('div', 'providerList');
      wrap.append(choices);
      const init = picker(choices, true);
      if (current.missing) note.textContent = '原先选择的提供商已不可用，请重新选择。';
      if (!blocked()) init();
    }
    function render() {
      dismiss();
      dismissHelp();
      wrap.replaceChildren();
      note.setAttribute('role', 'status');
      note.textContent = '';
      if (single) thread(); else settings();
      if (blocked()) note.textContent = '提供商由组织管理，无法更改。';
      else if (!data && single) note.textContent = '正在读取会话提供商…';
      wrap.append(note);
    }
    async function load() {
      if (busy || disposed) return;
      const turn = ++serial;
      try {
        const result = await request(rpc, { op: 'get', ...(threadId ? { threadId } : {}) });
        if (disposed || turn !== serial) return;
        data = result;
        render();
      } catch (e) { if (turn === serial) showError(e, true); }
    }
    render();
    if (single) wrap.showModal();
    load();
    if (!single) window.addEventListener('focus', () => { if (!pop && !tip) load(); }, options);
    return dispose;
  }
  function policyPanel(props, React) {
    const ref = React.useRef(null);
    const rpc = props.client?.rpc;
    const refresh = React.useRef(props.refresh);
    refresh.current = props.refresh;
    React.useEffect(() => mount(ref.current, { rpc, managed: props.managed, refresh: () => refresh.current?.() }),
      [rpc, props.selected, props.restart, props.managed, JSON.stringify(props.gateways?.map?.(x => [x?.id, x?.name, x?.baseUrl]))]);
    return React.createElement('div', { ref, style: { minWidth: 0, width: '100%' }, 'data-cwfp': 'providers' });
  }
  function openProviderDialog(rpc, threadId) {
    const host = node('div');
    host.setAttribute('data-cwfp', 'conversation');
    document.body.append(host);
    try { return mount(host, { rpc, threadId }); }
    catch (e) { host.remove(); throw e; }
  }
  return { policyPanel, openProviderDialog, describe, mount };
}

async function routingRequest(rpc, command) {
  if (!rpc?.sendRequest) throw Error('本地客户端尚未连接，请稍后再试。');
  const reply = await rpc.sendRequest('modelProvider/list', { __cwfpRouting: command }, { timeoutMs: 30000 });
  if (!reply?.__cwfpRouting) throw Error('未检测到配套的本地会话补丁。');
  return reply.__cwfpRouting;
}

module.exports = { routingRequest, createRoutingView };
