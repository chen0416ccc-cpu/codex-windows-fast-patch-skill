'use strict';

// Only acknowledge a pure selection. The native save still checks the expected
// version, handles managed configs and owns all edit, auth and restart state.
async function verifySelection({ scope, host, local, clientKey, initialClient, originalKey, editKey, previous,
  target, before, pending, readGateways, request, refresh }) {
  if (host !== local || pending || !previous || previous === target || !before?.response?.config) return false;
  try {
    const client = scope.get(clientKey, host);
    const current = () => client && client === initialClient && scope.get(clientKey, host) === client &&
      scope.get(originalKey, host) === previous && !scope.get(editKey, host);
    if (!current()) return false;
    const [after, active] = await Promise.all([readGateways(scope, host), request(client.rpc, { op: 'get' })]);
    const config = after?.response?.config;
    if (!current() || !config || active?.managed !== false || active.defaultId !== target ||
        !active.providers?.some(p => p.id === target) || (config.model_provider ?? 'openai') !== target ||
        before.authMode !== after.authMode || before.requirements?.modelProvider != null ||
        after.requirements?.modelProvider != null) return false;
    // Compare in memory only. Never log or persist provider configurations.
    const same = (a, b) => JSON.stringify(a ?? null) === JSON.stringify(b ?? null);
    if (!same(before.response.config.model_providers, config.model_providers) ||
        !same(before.requirements?.modelProviders, after.requirements?.modelProviders)) return false;
    const updated = await request(client.rpc, { op: 'syncDefault', provider: target });
    if (!current() || updated?.defaultId !== target || updated.managed !== false) return false;
    scope.set(originalKey, host, null);
    void refresh(scope.queryClient, host, true).catch(() => {});
    return true;
  } catch { return false; } // Keep Desktop's pending state when readback is inconclusive.
}

async function refreshProviders(cache, host, native = false) {
  // The footer's user-saved-config query reads through the config cache.
  // Drop stale config first. The native save refetches it on completion.
  await cache.invalidateQueries({ queryKey: ['config'], refetchType: native ? 'none' : 'active',
    predicate: q => q.queryKey[2] === host });
  await cache.invalidateQueries({ queryKey: ['user-saved-config', host] });
}

// The same React and menu primitives as the existing profile, settings and help
// rows. Mount the component only while Desktop's sidebar menu is open.
function createProviderFooter(React, Menu, Item, request, refreshProviders) {
  const h = React.createElement;
  const context = createContextUI(request);
  function icon(key) {
    const paths = {
      swap: 'M3 6.5h14m-3.5-3.5L17 6.5 13.5 10M17 13.5H3M6.5 10 3 13.5 6.5 17',
      stack: 'm10 2 8 4-8 4-8-4 8-4Zm-8 8 8 4 8-4M2 14l8 4 8-4',
      undo: 'M3 3v5h5M3.5 8A7 7 0 1 1 4 14',
      adjust: 'M2 5h4m4 0h8M2 15h8m4 0h4M10 5a2 2 0 1 1-4 0 2 2 0 0 1 4 0ZM14 15a2 2 0 1 1-4 0 2 2 0 0 1 4 0Z',
      model: 'm10 1.7 7.3 4.1v8.4L10 18.3l-7.3-4.1V5.8L10 1.7ZM3 6l7 4 7-4m-7 4v8',
      help: 'M18 10a8 8 0 1 1-16 0 8 8 0 1 1 16 0M7.7 7.5a2.35 2.35 0 1 1 3.6 2c-1 .6-1.3.9-1.3 1.8M10 14h.01'
    };
    return h('svg', { width: 18, height: 18, viewBox: '0 0 20 20', fill: 'none', stroke: 'currentColor',
      strokeWidth: 1.55, strokeLinecap: 'round', strokeLinejoin: 'round', 'aria-hidden': true }, h('path', { d: paths[key] }));
  }
  const privacy = '续聊时，相关历史和项目上下文可能会发给新提供商。';
  const followHelp = '开启后，未单独指定的普通会话跟随默认提供商。关闭后各用原提供商。侧边聊天默认跟随主会话，也可右键选择跟随默认提供商或固定到某一家。' + privacy;
  const quickHelp = '跟随默认的会话，已打开的立即切换，任务中的结束后切换，未打开的下次使用时切换。已固定的不变。';
  const clip = { display: 'block', minWidth: 0, overflow: 'hidden', textOverflow: 'ellipsis', whiteSpace: 'nowrap' };
  return function ProviderFooter({ client, cache, host, notify }) {
    const rpc = client?.rpc;
    const [data, setData] = React.useState(null);
    const [problem, setProblem] = React.useState('');
    const [panel, setPanel] = React.useState('list');
    const [busy, setBusy] = React.useState(false);
    const live = React.useRef(0), saving = React.useRef(false);
    const blocked = !data || data.managed || busy;
    const load = () => {
      if (saving.current) return;
      const step = ++live.current;
      setProblem('');
      request(rpc, { op: 'get' }).then(result => {
        if (live.current === step) setData(result);
      }).catch(() => {
        if (live.current === step) { setData(null); setProblem('无法读取提供商，点击重试'); }
      });
    };
    React.useEffect(() => {
      setData(null);
      saving.current = false;
      load();
      window.addEventListener('cwfp-provider-state-change', load);
      return () => { ++live.current; window.removeEventListener('cwfp-provider-state-change', load); };
    }, [rpc, host]);
    async function save(cmd) {
      if (saving.current || blocked) return;
      const step = ++live.current;
      saving.current = true;
      setBusy(true);
      setProblem('');
      try {
        const result = await request(rpc, cmd);
        if (live.current === step) {
          setData(cmd.op === 'contextToggle' ? { ...data, ...result } : result);
          setPanel('list');
        }
        if (result.syncErrors) notify('部分会话未切换，请在对应会话的提供商菜单中查看或重试。');
        // Refresh even if the menu closed during the request.
        if (cmd.op === 'default') {
          try { await refreshProviders(cache, host); }
          catch { notify('已切换。重新打开菜单可刷新列表。'); }
        }
        window.dispatchEvent(new Event('cwfp-provider-state-change'));
      } catch {
        const message = cmd.op === 'contextToggle' ? '未能确认模型特调状态，请重新读取。' : '未能确认更改，请重新读取提供商。';
        if (live.current === step) { setData(null); setProblem(message); }
        else notify(message);
      } finally {
        if (live.current === step) { setBusy(false); saving.current = false; }
      }
    }
    const item = (title, action, extra = {}) => h(Item, {
      disabled: busy, onSelect: e => { e.preventDefault(); if (!busy) action(); }, ...extra
    }, title);
    if (problem) return h(React.Fragment, null, item(problem, load, { leftIcon: icon('swap') }), h(Menu.Separator));
    const options = data?.providers ?? [];
    const current = options.find(p => p.id === data?.defaultId);
    const detail = p => {
      const duplicates = options.some(x => x.id !== p.id && x.name.toLowerCase() === p.name.toLowerCase() && x.host === p.host);
      return [p.host || (p.id === 'openai' ? '内置提供商' : ''), (!p.host || duplicates) && p.id !== p.name ? p.id : ''].filter(Boolean).join(' · ');
    };
    const active = current ? current.name : data ? '不可用' : '读取中…';
    const count = data?.exceptionCount || 0;
    const canRestore = !blocked && (data.follow || count > 0);
    const note = text => h('div', { role: 'status', style: { fontSize: 13, lineHeight: 1.55,
      padding: '7px 10px', maxWidth: 252, whiteSpace: 'normal', overflowWrap: 'anywhere' } }, text);
    let content;
    if (panel === 'confirm') {
      content = h(React.Fragment, null,
        note('关闭统一，' + (count ? '清除 ' + count + ' 条单独指定，' : '') + '普通会话恢复原提供商，侧边聊天重新跟随主会话。默认提供商不变。'),
        h(Menu.Separator), item('取消', () => setPanel('list')),
        item('确认恢复', () => save({ op: 'restoreAll' }), { leftIcon: icon('undo'), disabled: !canRestore }));
    } else if (panel === 'help') {
      content = h(React.Fragment, null, note(quickHelp), note(followHelp),
        h(Menu.Separator), item('返回提供商列表', () => setPanel('list')));
    } else {
      content = h(React.Fragment, null,
        h(Menu.Section, { size: 'up-to-seven-rows' }, options.map(p => context.split(React, h(Menu.CheckboxItem, {
          key: p.id, checked: p.id === data.defaultId, disabled: blocked,
          'aria-label': [p.name, detail(p)].filter(Boolean).join('，'), tooltipText: [p.name, p.host, p.id].filter(Boolean).join(' · '),
          SubText: detail(p) ? h('span', { style: { ...clip, maxWidth: 200 } }, detail(p)) : undefined,
          onSelect: e => { e.preventDefault(); if (data.defaultId !== p.id) save({ op: 'default', provider: p.id }); }
        }, p.name), p, rpc, blocked))),
        !options.length ? note('没有可用的提供商') : null,
        h(Menu.Separator),
        item('恢复原有绑定…', () => setPanel('confirm'), { leftIcon: icon('undo'), disabled: !canRestore,
          tooltipText: '清除单独指定并关闭统一。恢复前会再次确认。' }),
        item('切换说明', () => setPanel('help'), { leftIcon: icon('help'), tooltipText: quickHelp + followHelp }));
    }
    const alike = current && options.filter(p => p.name.toLowerCase() === current.name.toLowerCase());
    const subtitle = alike?.length > 1 ? (alike.filter(p => p.host === current.host).length > 1 ?
      current.id : current.host || current.id) : active;
    return h(React.Fragment, null,
      h(Menu.FlyoutSubmenuItem, {
        label: '默认提供商', ariaLabel: '快速切换默认提供商，当前为 ' + active,
        leftIcon: icon('swap'), disabled: !data, contentWidth: 'menu', contentSurface: 'opaque',
        alignToParentBottom: true, hoverDelayMs: 130,
        onOpenChange: open => { if (!open) setPanel('list'); },
        rightIcon: h('span', { className: 'text-tertiary', style: { ...clip, maxWidth: 102, fontSize: 13 } }, subtitle)
      }, content),
      h(Menu.CheckboxItem, { checked: !!data?.follow, indicator: 'switch', disabled: blocked,
        leftIcon: icon('stack'), tooltipText: data?.managed ? '提供商选择由组织管理' : followHelp,
        onSelect: e => { e.preventDefault(); if (!blocked) save({ op: 'policy', follow: !data.follow }); }
      }, '统一使用默认提供商'),
      h(Item, { leftIcon: icon('adjust'), disabled: blocked, onSelect: () => context.popup(rpc),
        tooltipText: '按模型设置上下文窗口和自动压缩阈值' }, '模型上下文设置'),
      h(Menu.CheckboxItem, { checked: !!data?.contextEnabled, indicator: 'switch', disabled: blocked,
        leftIcon: icon('model'), tooltipText: '已特调的模型优先使用模型设置。关闭后保留设置，重新跟随各自的提供商。',
        onSelect: e => { e.preventDefault(); if (!blocked) save({ op: 'contextToggle',
          enabled: !data.contextEnabled, revision: data.contextRevision }); }
      }, '启用模型特调'),
      h(Menu.Separator));
  };
}

module.exports = { verifySelection, refreshProviders, createProviderFooter };
