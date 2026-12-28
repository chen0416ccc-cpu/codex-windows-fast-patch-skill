'use strict';

// Shared by the menu chunks and the settings picker. The dialog lives outside
// the transient menu so focus restoration and unmount do not lose the editor.
function createContextUI(request) {
  const stroke = 'M3 6h4m4 0h10M3 17h10m4 0h4M11 6a2 2 0 1 1-4 0 2 2 0 0 1 4 0Zm6 11a2 2 0 1 1-4 0 2 2 0 0 1 4 0Z';
  const format = n => n.toLocaleString('en-US');
  const short = n => !(n % 1000000) ? n / 1000000 + 'M' : !(n % 1000) ? n / 1000 + 'K' : format(n);
  const label = p => '设置 ' + p.name + ' 的上下文' + (p.limit ? ' · ' + short(p.limit.window) : '');
  const node = (tag, cls, text) => {
    const e = document.createElement(tag);
    if (cls) e.className = cls;
    if (text != null) e.textContent = text;
    return e;
  };
  function button(cls, text, action, title = text) {
    const b = node('button', cls, text);
    b.type = 'button';
    b.setAttribute('aria-label', title);
    b.onclick = action;
    return b;
  }
  function icon(d = stroke) {
    const svg = document.createElementNS('http://www.w3.org/2000/svg', 'svg');
    const path = document.createElementNS(svg.namespaceURI, 'path');
    for (const [k, v] of Object.entries({ width: 17, height: 17, viewBox: '0 0 24 24', fill: 'none', stroke: 'currentColor',
      'stroke-width': 1.8, 'stroke-linecap': 'round', 'stroke-linejoin': 'round', 'aria-hidden': true })) svg.setAttribute(k, v);
    path.setAttribute('d', d);
    svg.append(path);
    return svg;
  }
  function popup(rpc, p, getRpc) {
    // Menu items normally close their entire chain on Select. A separate
    // sibling button must dismiss the flyout without selecting a radio item.
    const menu = document.activeElement?.closest?.('[role=menu]');
    if (menu) menu.dispatchEvent(new KeyboardEvent('keydown', { key: 'Escape', bubbles: true, cancelable: true }));
    requestAnimationFrame(() => {
      const parent = document.activeElement?.closest?.('[role=menu]');
      if (parent) parent.dispatchEvent(new KeyboardEvent('keydown', { key: 'Escape', bubbles: true, cancelable: true }));
      requestAnimationFrame(() => open(rpc, p, getRpc));
    });
  }
  function split(React, item, provider, rpc, blocked, getRpc) {
    if (!provider) return item;
    const h = React.createElement;
    const stop = e => e.stopPropagation();
    const tune = h('button', { type: 'button', 'aria-label': label(provider), title: label(provider), disabled: blocked,
      'data-cwfp-limit': 'provider', 'aria-haspopup': 'dialog',
      onPointerDown: stop, onPointerUp: stop, onMouseDown: stop, onKeyDown: e => {
        if (e.key === 'Enter' || e.key === ' ') stop(e);
      },
      onClick: e => { e.preventDefault(); stop(e); if (!blocked) popup(rpc, provider, getRpc); },
      onMouseEnter: e => { e.currentTarget.style.background = 'color-mix(in srgb,currentColor 11%,transparent)'; },
      onMouseLeave: e => { e.currentTarget.style.background = 'transparent'; },
      style: { alignItems: 'center', justifyContent: 'center', display: 'inline-flex', border: 0, flexShrink: 0,
        height: 30, minWidth: 30, borderRadius: 8, gap: 4, marginInlineEnd: 3, background: 'transparent',
        fontSize: 12, padding: '0 6px', color: 'inherit', opacity: blocked ? 0.4 : 0.82, cursor: blocked ? 'default' : 'pointer' }
    }, provider.limit ? short(provider.limit.window) : null,
    h('svg', { width: 16, height: 16, viewBox: '0 0 24 24', fill: 'none', stroke: 'currentColor', strokeWidth: 1.8,
      strokeLinecap: 'round', strokeLinejoin: 'round', 'aria-hidden': true }, h('path', { d: stroke })));
    return h('div', { key: provider.id, style: { display: 'flex', alignItems: 'center', width: '100%', minWidth: 0 } },
      h('div', { style: { flex: 1, minWidth: 0 } }, item), tune);
  }
  function pickerButton(provider, rpc, close, blocked) {
    const b = button('limitButton', provider.limit ? short(provider.limit.window) : '', e => {
      e.stopPropagation();
      close();
      popup(rpc, provider);
    }, label(provider));
    b.title = label(provider);
    b.setAttribute('aria-haspopup', 'dialog');
    b.append(icon());
    b.disabled = blocked;
    return b;
  }
  const css = `
:host{color-scheme:inherit;font:inherit;pointer-events:auto}
*{box-sizing:border-box}
[hidden]{display:none!important}
dialog{
 --fg:light-dark(#202124,#f4f4f5);--muted:light-dark(#68686d,#b0b1b6);--line:light-dark(#0002,#fff2);
 --surface:light-dark(#fff,#242527);--hover:light-dark(#0000000a,#ffffff0f);--accent:light-dark(#0969cb,#82bbff);
 --tint:light-dark(#e9f3ff,#263b55);--focus:light-dark(#197cf1,#539cff);
 font:inherit;font-size:14px;line-height:1.45;color:var(--fg);background:var(--surface);border:1px solid var(--line);
 width:min(434px,calc(100vw - 24px));max-width:none;max-height:calc(100dvh - 28px);border-radius:20px;
 box-shadow:0 22px 78px #0004;overflow:auto;overscroll-behavior:contain;padding:0;margin:auto;
 pointer-events:auto;-webkit-app-region:no-drag;user-select:none;text-align:start;scrollbar-width:thin
}
dialog::backdrop{background:#0006}
button,input{appearance:none;font:inherit;color:inherit;min-width:0;border:0;background:none;margin:0;padding:0}
button{cursor:pointer;display:inline-flex;align-items:center;justify-content:center;border-radius:9px;gap:6px;transition:background-color .12s}
button:disabled{cursor:default;opacity:.45}
button:focus-visible,input:focus-visible{outline:2px solid var(--focus);outline-offset:2px}
button:not([disabled]):not(.primary):not(.switch):hover{background:var(--hover)}
h2,h3,p{margin:0}h2{font-size:17px;font-weight:600}h3{font-size:15px;font-weight:550}
header,.row,.bar,.field,footer,.presets,.flex,.entry,.meta,.search{display:flex;align-items:center;min-width:0}
header{gap:6px;padding:16px 18px 12px 21px}header h2{flex:1}
.back,.close{width:29px;height:29px;color:var(--muted)}
section{padding:0 22px 20px}
.meta{gap:11px;padding:2px 0 18px;margin-bottom:17px;border-bottom:1px solid var(--line)}
.glyph{display:grid;place-items:center;width:34px;height:34px;flex:none;color:var(--accent);border-radius:10px;background:var(--tint)}
.names{min-width:0;flex:1;text-align:start}.names>*{overflow:hidden;text-overflow:ellipsis;white-space:nowrap}
.small,.unit,.muted,.help,.close,.back,.minor{color:var(--muted);font-size:13px}
.tag{font-size:12px;color:var(--muted);white-space:nowrap}.custom{color:var(--accent);font-variant-numeric:tabular-nums}
.row{gap:5px;font-weight:500}.bar{justify-content:space-between;gap:8px}
.field,.search{border-radius:10px;border:1px solid var(--line);padding:8px 12px;gap:8px;margin-top:9px;min-height:40px}
.field:focus-within,.search:focus-within{border-color:var(--focus);box-shadow:0 0 0 2px var(--tint)}
.field input,.search input{flex:1;width:100%;outline:none;font-variant-numeric:tabular-nums}
.field:has(input:disabled){background:var(--hover);color:var(--muted)}
.field:has([aria-invalid=true]){border-color:light-dark(#b62827,#ff9595)}
.presets{gap:5px;margin:9px 0 21px}.presets button{flex:1;min-height:30px;font-size:13px;border:1px solid var(--line)}
.presets button[aria-pressed=true]{background:var(--tint);color:var(--accent);border-color:var(--accent)}
.switch{background:light-dark(#aaaeb4,#616267);border-radius:18px;width:34px;height:20px;position:relative;flex:none}
.switch::before{content:"";width:14px;height:14px;border-radius:100%;background:white;position:absolute;inset:3px auto auto 3px;transition:transform .13s}
.switch[aria-checked=true]{background:#1677e8}.switch[aria-checked=true]::before{transform:translateX(14px)}
.flex{gap:7px}.flex .small{white-space:nowrap}
.help{border-radius:50%;width:22px;height:22px}
.help svg{width:16px;height:16px}
.tip{position:fixed;inset:auto;z-index:4;color:white;background:#333539;box-shadow:0 4px 16px #0003;padding:10px 12px;
 border:1px solid #fff2;border-radius:10px;font-size:13px;line-height:1.55;max-width:min(274px,calc(100vw - 20px));pointer-events:none;margin:0}
footer{padding:14px 20px;border-top:1px solid var(--line);gap:8px}
footer button{min-height:33px;padding:6px 13px;font-weight:500;font-size:13px}
.minor{margin-inline-end:auto;padding-inline:4px}.primary{background:var(--fg);color:var(--surface);min-width:65px}
.primary:enabled:hover{opacity:.87}.alert{color:light-dark(#b62827,#ff9993);font-size:13px;margin:0 22px 12px}
.notice{color:var(--muted);padding:18px 0;text-align:center;font-size:13px}
.list{margin:10px -8px -9px;padding:0 2px;max-height:min(388px,calc(100dvh - 221px));min-height:66px;overflow:auto;scrollbar-width:thin;overscroll-behavior:contain}
.entry{width:100%;gap:10px;padding:10px;text-align:start;min-height:45px}.entry:focus-visible{outline-offset:-2px}
.entry .names{font-size:14px;font-weight:500}.entry .small{font-size:12px;font-weight:400}.entry svg,.search svg{color:var(--muted);flex:none}
.bar.toggle{padding:3px 0 7px}.list .entry:disabled{opacity:.66}
@media(max-width:380px){section{padding-inline:14px}header{padding-inline:13px}footer{padding-inline:12px;gap:4px}.row{font-size:13px;gap:1px}.small,.unit{font-size:12px}.bar{gap:4px}}
@media(prefers-reduced-motion:reduce){*{transition:none!important}}
@media(forced-colors:active){button{border:1px solid ButtonText}button[aria-checked=true],button[aria-pressed=true]{outline:2px solid Highlight}}
`;
  function open(rpc, provider, getRpc) {
    if (document.querySelector('[data-cwfp="context"]')) return;
    const host = node('div');
    host.dataset.cwfp = 'context';
    const root = host.attachShadow({ mode: 'open' });
    const dialog = node('dialog'), tip = node('div', 'tip');
    tip.popover = 'manual';
    tip.setAttribute('role', 'tooltip');
    root.append(node('style', '', css), dialog);
    document.body.append(host);
    const kind = provider ? 'provider' : 'model';
    let busy = false, state, query = '', top = 0, anchor;
    const close = () => { if (!busy) { dialog.close(); host.remove(); } };
    dialog.addEventListener('cancel', e => { e.preventDefault(); if (anchor) hide(); else close(); });
    dialog.addEventListener('close', () => host.remove(), { once: true });
    dialog.addEventListener('click', e => {
      if (e.target !== dialog) return;
      const r = dialog.getBoundingClientRect();
      if (e.clientX < r.left || e.clientX > r.right || e.clientY < r.top || e.clientY > r.bottom) close();
    });
    dialog.addEventListener('keydown', e => {
      e.stopPropagation();
      if (e.key === 'Escape') { e.preventDefault(); if (anchor) hide(); else close(); }
    });
    function hide() {
      if (tip.matches(':popover-open')) tip.hidePopover();
      anchor?.setAttribute('aria-expanded', 'false');
      anchor = null;
    }
    function help(name, text) {
      let pinned = false;
      const b = button('help', '', () => {
        if (anchor === b && pinned) { hide(); pinned = false; }
        else { show(); pinned = true; }
      }, name + '说明');
      b.append(icon('M22 12a10 10 0 1 1-20 0 10 10 0 0 1 20 0ZM9 9a3 3 0 1 1 4.6 2.55C12 12.4 12 12.8 12 14M12 17h.01'));
      b.setAttribute('aria-expanded', 'false');
      function show() {
        hide();
        anchor = b;
        tip.textContent = text;
        b.setAttribute('aria-expanded', 'true');
        tip.showPopover();
        const r = b.getBoundingClientRect();
        tip.style.left = Math.max(8, Math.min(innerWidth - tip.offsetWidth - 8, r.left - 20)) + 'px';
        tip.style.top = Math.max(8, r.top > tip.offsetHeight + 13 ? r.top - tip.offsetHeight - 6 :
          Math.min(innerHeight - tip.offsetHeight - 8, r.bottom + 6)) + 'px';
      }
      b.onmouseenter = show;
      b.onmouseleave = () => { if (!pinned && anchor === b) hide(); };
      b.onblur = () => { if (anchor === b) hide(); pinned = false; };
      return b;
    }
    const status = node('p', 'alert');
    status.setAttribute('role', 'alert');
    function message(text = '') { status.textContent = text; status.hidden = !text; }
    function frame(title, back) {
      hide();
      message();
      const header = node('header'), body = node('section');
      const x = button('close', '', close, '关闭');
      x.append(icon('M6 6l12 12M18 6 6 18'));
      if (back) {
        const b = button('back', '', back, '返回模型列表');
        b.append(icon('m15 5-7 7 7 7'));
        header.append(b);
      }
      header.append(node('h2', '', title), x);
      dialog.setAttribute('aria-label', title);
      dialog.replaceChildren(header, body, status, tip);
      dialog.scrollTop = 0;
      return body;
    }
    const title = provider ? '提供商上下文' : '模型上下文';
    frame(title).append(node('p', 'notice', '正在读取…'));
    try { dialog.showModal(); } catch (e) { host.remove(); throw e; }
    function toggle(name, enabled, action) {
      const b = button('switch', '', action, name);
      b.setAttribute('role', 'switch');
      b.setAttribute('aria-checked', String(enabled));
      return b;
    }
    async function rpcCall(command) {
      if (getRpc && getRpc() !== rpc) throw Error('connection');
      return request(rpc, command);
    }
    async function save(command, done) {
      if (busy || !host.isConnected || state.managed) return;
      hide();
      busy = true;
      dialog.setAttribute('aria-busy', 'true');
      const controls = [...dialog.querySelectorAll('button:enabled,input:enabled')];
      controls.forEach(b => { b.disabled = true; });
      try {
        const result = await rpcCall({ ...command, revision: state.contextRevision });
        Object.assign(state, result);
        window.dispatchEvent(new Event('cwfp-provider-state-change'));
      } catch (e) {
        controls.forEach(b => { b.disabled = false; });
        message(String(e?.message).includes('已变化') ? '另一窗口已修改设置，请关闭后重新打开。' : '未能确认保存结果，请重新打开核对。');
        return;
      } finally { busy = false; dialog.removeAttribute('aria-busy'); }
      done();
    }
    const modelHelp = '开启后，单独设置的模型在所有提供商下都优先使用这里的值。关闭后保留设置，所有模型重新跟随各自的提供商。';
    function list() {
      const body = frame(title);
      const bar = node('div', 'bar toggle'), row = node('div', 'row');
      row.append(node('span', '', '启用模型特调'), help('模型特调', modelHelp));
      const sw = toggle('启用模型特调', state.contextEnabled, () => save({ op: 'contextToggle', enabled: !state.contextEnabled }, list));
      sw.disabled = state.managed;
      bar.append(row, sw);
      const input = node('input');
      input.type = 'search';
      input.value = query;
      input.placeholder = '搜索模型名称或 ID';
      input.setAttribute('aria-label', '搜索模型');
      const search = node('label', 'search');
      search.append(icon('M17 10a7 7 0 1 1-14 0 7 7 0 0 1 14 0Zm-2 5 6 6'), input);
      const box = node('div', 'list');
      const draw = () => {
        const term = query.trim().toLowerCase();
        box.replaceChildren();
        for (const m of state.items) {
          if (!(m.name + ' ' + m.id).toLowerCase().includes(term)) continue;
          const b = button('entry', '', () => { top = box.scrollTop; editor(m); }, m.id);
          b.disabled = !state.contextEnabled || state.managed;
          const names = node('span', 'names');
          names.append(node('div', '', m.name));
          if (m.id.toLowerCase() !== m.name.toLowerCase()) names.append(node('div', 'small', m.id));
          const custom = m.limit && state.contextEnabled;
          b.append(names, node('span', custom ? 'tag custom' : 'tag', custom ? short(m.limit.window) : '跟随提供商'),
            icon('m9 6 6 6-6 6'));
          b.title = m.id;
          box.append(b);
        }
        if (!box.childElementCount) box.append(node('p', 'notice', term ? '没有匹配的模型' : '暂无可用模型'));
      };
      input.oninput = () => { query = input.value; draw(); };
      input.onkeydown = e => {
        if (e.isComposing) return;
        if (e.key === 'Enter') box.querySelector('.entry:enabled')?.click();
        if (e.key === 'ArrowDown') box.querySelector('.entry:enabled')?.focus();
      };
      body.append(bar, search, box);
      draw();
      box.scrollTop = top;
      if (state.contextEnabled) input.focus({ preventScroll: true });
      else sw.focus({ preventScroll: true });
    }
    function editor(item) {
      const model = kind === 'model';
      const body = frame(title, model ? list : null);
      const fallback = model ? '跟随提供商' : '跟随全局';
      const meta = node('div', 'meta'), names = node('div', 'names'), glyph = node('div', 'glyph');
      glyph.append(icon(model ? 'm12 2 9 5-9 5-9-5 9-5Zm-9 10 9 5 9-5M3 17l9 5 9-5' :
        'M4 4h16v6H4ZM4 14h16v6H4ZM7 7h.01M7 17h.01'));
      names.append(node('h3', '', item.name));
      const detail = [provider?.host, (!provider?.host || provider?.id !== provider?.name) && item.id !== item.name && item.id].filter(Boolean).join(' · ');
      if (detail) names.append(node('div', 'small', detail));
      names.title = [item.name, provider?.host, item.id].filter(Boolean).join(' · ');
      meta.append(glyph, names, node('span', 'tag', item.limit ? '已设 ' + short(item.limit.window) : fallback));
      const label = (name, info) => {
        const row = node('div', 'row');
        row.append(node('span', '', name), help(name, info));
        return row;
      };
      function number(name, initial, placeholder) {
        const wrap = node('label', 'field'), input = node('input');
        input.inputMode = 'numeric';
        input.autocomplete = 'off';
        input.spellcheck = false;
        input.setAttribute('aria-label', name);
        input.value = initial ? String(initial) : '';
        input.placeholder = placeholder;
        wrap.append(input, node('span', 'unit', 'tokens'));
        return { wrap, input };
      }
      const win = number('上下文窗口', item.limit?.window, !model && state.globalWindow ? '全局 ' + format(state.globalWindow) : '输入长度');
      let auto = item.limit?.compact == null;
      const compact = number('自动压缩阈值', item.limit?.compact, '输入阈值');
      let manual = compact.input.value;
      const presets = node('div', 'presets');
      for (const n of [64000, 128000, 256000, 512000, 1000000]) {
        const b = button('', short(n), () => { win.input.value = format(n); update(); });
        b.dataset.tokens = n;
        presets.append(b);
      }
      const bar = node('div', 'bar'), calc = node('div', 'flex');
      const sw = toggle('自动计算压缩阈值', auto, () => {
        if (!auto) manual = compact.input.value;
        auto = !auto;
        if (!auto) compact.input.value = manual || compact.input.value;
        update();
        if (!auto) compact.input.select();
      });
      const mode = node('span', 'small');
      calc.append(mode, sw);
      bar.append(label('自动压缩阈值', '达到阈值后，Codex 可压缩较早的历史。自动值取窗口的 85%，关闭自动计算可手填。调大窗口不会自动还原已压缩的历史。'), calc);
      body.append(meta, label('上下文窗口', '按 token 数设置。1K 为 1,000，1M 为 1,000,000。实际可用容量受模型和提供商限制。' +
        (model ? modelHelp : '启用模型特调后，已特调的模型优先。')), win.wrap, presets, bar, compact.wrap);
      const footer = node('footer');
      const commit = value => save({ op: 'contextSet', kind, key: item.id, value }, () => {
        item.limit = value;
        if (model) list(); else close();
      });
      const reset = button('minor', '恢复' + fallback, () => commit(null));
      reset.disabled = !item.limit || state.managed;
      const submit = button('primary', '保存', () => {
        const v = update();
        if (v && !submit.disabled) commit(v);
      });
      footer.append(reset, button('', '取消', model ? list : close), submit);
      dialog.append(footer);
      const integer = input => {
        const text = input.value.trim();
        if (!/^(?:\d+|\d{1,3}(?:,\d{3})+)$/.test(text)) return 0;
        const n = Number(text.replaceAll(',', ''));
        return Number.isSafeInteger(n) ? n : 0;
      };
      function update() {
        const w = integer(win.input);
        if (auto) compact.input.value = w > 1 ? format(Math.floor(w * 0.85)) : '';
        compact.input.placeholder = auto ? '随窗口自动计算' : '输入阈值';
        compact.input.disabled = auto || state.managed;
        sw.setAttribute('aria-checked', String(auto));
        mode.textContent = auto ? '自动 85%' : '手动';
        const c = integer(compact.input);
        for (const b of presets.children) b.setAttribute('aria-pressed', String(Number(b.dataset.tokens) === w));
        const badWindow = w < 2, badCompact = !auto && (c <= 0 || c >= w);
        const problem = badWindow ? (win.input.value ? '请输入大于 1 的整数。' : '') :
          badCompact ? '压缩阈值须为正整数且小于上下文窗口。' : '';
        message(problem);
        win.input.setAttribute('aria-invalid', String(!!problem && badWindow));
        compact.input.setAttribute('aria-invalid', String(!badWindow && badCompact));
        const value = { window: w, compact: auto ? null : c };
        submit.disabled = !!(state.managed || busy || badWindow || badCompact ||
          (item.limit?.window === w && item.limit.compact === value.compact));
        return badWindow || badCompact ? null : value;
      }
      for (const input of [win.input, compact.input]) {
        input.oninput = update;
        input.onkeydown = e => { if (e.key === 'Enter' && !e.isComposing) submit.click(); };
      }
      update();
      win.input.focus({ preventScroll: true });
    }
    rpcCall({ op: 'contexts', kind }).then(data => {
      if (!host.isConnected) return;
      state = data;
      if (state.managed) { frame(title).append(node('p', 'notice', '提供商由组织管理')); return; }
      if (!provider) return list();
      const item = data.items.find(p => p.id === provider.id);
      if (!item) throw Error('unavailable');
      editor(item);
    }).catch(() => {
      if (host.isConnected) { frame(title); message('无法读取当前设置，请关闭后重新打开。'); }
    });
  }
  return { open, popup, split, pickerButton };
}
module.exports = { createContextUI };
