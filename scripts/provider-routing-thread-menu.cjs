'use strict';

// One descriptor tree for both of Desktop's conversation menus. Keep provider
// labels out of message templates, item IDs, selectors and markup.
function createThreadMenu(React, request) {
  const h = React.createElement;
  const writes = new Map();
  const clip = { display: 'block', minWidth: 0, overflow: 'hidden', textOverflow: 'ellipsis', whiteSpace: 'nowrap' };
  const label = text => ({ message: { id: 'cwfp.provider.choice', defaultMessage: '{label}' }, messageValues: { label: text } });
  const failure = '会话提供商未能确认，请重新打开菜单查看。';
  // Only display known local reasons. An upstream error can contain private
  // provider fields, full URLs or a stack trace.
  // Bridge errors may include an RPC prefix, credentials or absolute paths.
  // Only render fixed local strings. Permanent restrictions have no retry.
  const blocked = [
    '子代理会话不支持切换提供商。', '临时会话不支持切换提供商。', '共享会话不支持切换提供商。',
    '自动化任务不支持切换提供商。', '归档会话请先取消归档。', '此来源的会话不支持切换提供商。',
    '此类会话不支持切换提供商。', '仅支持本地 Windows 会话。'
  ];
  function readFailure(error, fallback = true) {
    const msg = String(error?.message || '');
    const reason = blocked.find(text => msg.includes(text));
    if (reason) return { error: reason, retry: false };
    for (const [part, text] of [
      ['无法核实侧边聊天', '无法核实侧聊所属的主会话'],
      ['会话尚未保存', '会话尚未保存'],
      ['无法核实会话索引', '无法核实会话索引'],
      ['无法核实原会话绑定', '无法读取当前提供商'],
      ['主会话正在切换', '主会话正在切换'],
      ['本地客户端尚未连接', '客户端尚未连接'],
      ['未检测到配套', '未检测到会话补丁'],
      ['策略记录异常', '提供商设置异常'],
      ['会话状态已变化', '会话状态已变化']
    ]) if (msg.includes(part)) return { error: text, retry: true };
    return fallback ? { error: '暂时无法读取提供商', retry: true } : null;
  }
  function failureReason(error) {
    const known = readFailure(error, false);
    if (known) return known.error;
    const msg = String(error?.message || '');
    for (const [part, text] of [
      ['自动恢复未完成', '自动恢复未完成，请重新打开会话，核对当前提供商后重试。'],
      ['无法确认上一轮', '无法确认上一轮任务已结束。已保留原绑定，请刷新后重试。'],
      ['会话正在运行', '任务仍在运行，结束后再重试。'],
      ['会话正在切换', '会话正在切换，请稍后重试。'],
      ['其他窗口', '其他窗口仍在使用这条会话，请关闭相应窗口后重试。'],
      ['不可用', '目标提供商已不可用，请重新选择。'],
      ['受管理', '提供商由组织管理，无法切换。'],
      ['路径或绑定已改变', '会话路径或绑定已改变，请重新打开会话。'],
      ['已保留原绑定', '提供商切换失败，已保留原绑定。重新打开菜单可重试。'],
      ['切换后的绑定', '绑定与选择不符，请重新打开菜单核对。'],
      ['会话连接已改变', '会话连接已改变，请重新打开菜单。']
    ]) if (msg.includes(part)) return text;
    return failure;
  }
  function rows(data) {
    const { providers, route, follow, defaultId, current, effectiveId } = data;
    const original = route?.original || current;
    const mode = route?.mode || 'inherit';
    const pending = !!effectiveId && effectiveId !== current;
    const byId = new Map(providers.map(p => [p.id, p]));
    const detail = p => {
      const same = providers.some(x => x.id !== p.id && x.host === p.host && x.name.toLowerCase() === p.name.toLowerCase());
      return [p.host || (p.id === 'openai' ? '内置提供商' : ''), (same || !p.host) && p.id !== p.name ? p.id : ''].filter(Boolean).join(' · ');
    };
    function choice(action, id, name) {
      const p = byId.get(id);
      const checked = action === mode && (mode !== 'fixed' || route.provider === id);
      const title = name || p?.name || id;
      const subtitle = !p ? id + ' · 不可用' : [name && p.name, detail(p)].filter(Boolean).join(' · ');
      const command = action === 'fixed' ? { mode: action, provider: id } : { mode: action };
      const badge = checked && pending ? (p ? '待切换' : '不可用') : '';
      return { title, subtitle, checked, badge, retry: !!(checked && pending && data.failed), command, disabled: data.managed || !p };
    }
    const top = [data.parentProvider ? choice('inherit', data.parentProvider, '跟随主会话') :
      choice('inherit', follow ? defaultId : original,
        follow ? '跟随默认提供商' : mode === 'original' ? '取消单独指定' : '使用原提供商')];
    if (data.parentProvider) top.push(choice('default', defaultId, '跟随默认提供商'));
    if (data.parentProvider || follow || mode === 'original') top.push(choice('original', original, '固定到原提供商'));
    const items = providers.map(p => choice('fixed', p.id));
    if (mode === 'fixed' && !byId.has(route.provider)) items.unshift(choice('fixed', route.provider));
    const bound = byId.get(current);
    const actual = bound ? [bound.name, detail(bound)].filter(Boolean).join(' · ') : current;
    const note = data.managed ? '提供商由组织管理' :
      pending ? (data.active ? '任务中使用 ' : '当前使用 ') + actual :
      !byId.has(effectiveId) ? '当前提供商不可用，请重新选择' :
      data.active ? '更改将在下次发送时生效' : '';
    return { top, items, note };
  }
  async function read(rpc, threadId) {
    // A quick reopen must not race a still pending selection in the other menu.
    await writes.get(threadId);
    const data = await request(rpc, { op: 'get', threadId });
    if (!data?.current || !Array.isArray(data.providers)) throw Error('Missing conversation');
    return data;
  }
  function choose(ctx, row) {
    const { threadId, rpc, notify } = ctx;
    if (row.disabled || (row.checked && !row.retry) || writes.has(threadId)) return;
    try { if (ctx.getRpc() !== rpc) { notify(failure); return; } }
    catch { notify(failure); return; }
    const op = request(rpc, { op: 'route', threadId, ...row.command }).then(data => {
      if (data.route?.mode !== row.command.mode ||
          (row.command.mode === 'fixed' && data.effectiveId !== row.command.provider)) throw Error('Route changed');
      window.dispatchEvent(new Event('cwfp-provider-state-change'));
    }).catch(error => notify(failureReason(error))).finally(() => writes.delete(threadId));
    writes.set(threadId, op);
    return op;
  }
  function List({ render, ctx }) {
    const { threadId, getRpc } = ctx;
    const [state, setState] = React.useState(null);
    const [attempt, retry] = React.useState(0);
    const viewport = React.useRef(null);
    React.useLayoutEffect(() => {
      const box = viewport.current;
      const selected = box?.querySelector('[aria-checked="true"]');
      if (!selected) return;
      const dy = selected.getBoundingClientRect().bottom - box.getBoundingClientRect().bottom;
      if (dy > 0) box.scrollTop += Math.ceil(dy);
    }, [state]);
    React.useEffect(() => {
      let live = true;
      Promise.resolve().then(async () => {
        if (!live) return;
        const rpc = getRpc();
        const data = await read(rpc, threadId);
        if (live) setState({ ...rows(data), rpc });
      }).catch(error => { if (live) setState(readFailure(error)); });
      return () => { live = false; };
    }, [threadId, attempt]);
    function line(row, id, retrying = false) {
      const { title, subtitle, checked, disabled } = row;
      const full = [title, subtitle, row.badge].filter(Boolean).join(' · ');
      const base = render({ id, type: retrying ? 'normal' : 'radio', ...label(full), enabled: !disabled, checked,
        onSelect: () => choose({ ...ctx, rpc: state.rpc }, row) });
      // ContextMenu wraps its Item in a tooltip. The title menu returns Item
      // directly. Keep the actual item primitive, including focus and dismissal.
      const wrapped = typeof base.props.children?.props?.onSelect === 'function';
      const item = wrapped ? base.props.children : base;
      const props = { key: id, disabled, 'aria-label': full, textValue: title };
      if (!wrapped) props.RightIcon = undefined;
      if (retrying) props.onSelect = event => {
        event.preventDefault();
        setState(null);
        retry(n => n + 1);
      };
      const content = h('span', { title: full, style: { display: 'flex', alignItems: 'center', width: '100%',
        gap: 8, minWidth: 0, textAlign: 'start', lineHeight: 1.32 } },
        h('span', { style: { flex: 1, minWidth: 0 } },
          h('span', { dir: 'auto', style: clip }, title),
          subtitle ? h('span', { dir: 'auto', className: 'text-tertiary', style: { ...clip, fontSize: '0.88em',
            fontWeight: 400, marginTop: 1 } }, subtitle) : null),
        row.badge ? h('span', { className: 'text-tertiary', style: { fontSize: '0.86em', flexShrink: 0,
          fontWeight: 500, whiteSpace: 'nowrap' } }, row.badge) :
        checked ? h('svg', { width: 16, height: 16, viewBox: '0 0 20 20', 'aria-hidden': true, fill: 'none',
          stroke: 'currentColor', strokeWidth: 1.9, strokeLinecap: 'round', strokeLinejoin: 'round' },
        h('path', { d: 'm3 10 4 4L17 4' })) : null);
      const child = React.cloneElement(item, props, content);
      return wrapped ? React.cloneElement(base, { key: id }, child) : child;
    }
    const note = text => h('div', { role: 'status', className: 'text-tertiary',
      title: text, style: { padding: '6px 9px', fontSize: 13, lineHeight: 1.4,
        whiteSpace: 'normal', overflowWrap: 'anywhere' } }, text);
    const box = { width: 'min(248px, calc(100vw - 38px))', maxWidth: '100%', minWidth: 0 };
    if (!state || state.error) return h('div', { style: box }, !state ? note('正在读取提供商…') :
      state.retry ? line({ title: state.error, subtitle: '点击重试' }, 'cwfp-retry', true) : note(state.error));
    return h('div', { style: box },
      state.note ? note(state.note) : null,
      state.top.map((row, i) => line(row, 'cwfp-rule-' + i)),
      state.items.length ? render({ id: 'cwfp-divider', type: 'separator' }) : null,
      h('div', { ref: viewport, style: { overflowY: 'auto', overscrollBehavior: 'contain', maxHeight: 'min(300px, 48vh)' } },
        state.items.map((row, i) => line(row, 'cwfp-provider-' + i))));
  }
  // OS menus serialize descriptors before opening and cannot mount React.
  // Bound the wait, then leave all unrelated menu actions available on failure.
  async function native(getRpc, threadId) {
    let timer;
    try {
      const rpc = getRpc();
      const data = await Promise.race([read(rpc, threadId), new Promise(resolve => {
        timer = setTimeout(() => resolve(null), 1100);
      })]);
      return data && { ...rows(data), rpc };
    } catch (error) { return readFailure(error); } finally { clearTimeout(timer); }
  }
  function submenu(ctx, snapshot) {
    if (snapshot === undefined) return [{ id: 'cwfp-options', ...label('会话提供商'), enabled: false,
      renderWithPresentation: render => h(List, { key: ctx.threadId, render, ctx }) }];
    if (!snapshot || snapshot.error) {
      const text = snapshot?.error || '读取超时';
      const retry = snapshot?.retry !== false;
      return [{ id: 'cwfp-unavailable', ...label(retry ? text + '，请重新打开菜单' : text), enabled: false }];
    }
    const { top, items, note, rpc } = snapshot;
    const options = [...top, ...items].map((row, i) => ({ id: 'cwfp-choice-' + i, type: 'radio',
      ...label([row.badge, row.title, row.subtitle].filter(Boolean).join(' · ')), checked: row.checked && !row.badge, enabled: !row.disabled,
      onSelect: () => choose({ ...ctx, rpc }, row) }));
    if (items.length) options.splice(top.length, 0, { id: 'cwfp-divider', type: 'separator' });
    if (note) options.unshift({ id: 'cwfp-note', ...label(note), enabled: false });
    return options;
  }
  return { submenu, native, rows };
}

module.exports = { createThreadMenu };
