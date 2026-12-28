'use strict';

const assert = require('node:assert/strict');
const path = require('node:path');
const { inspect, readEntry } = require('./patch-provider-routing.cjs');

// Exercise the installed tab strip, summary and pinned sidebar adapters on
// synthetic state. Only run the narrowly hashed snippets from this build.
function sideSurfaces(archive, mod, scope, summary, { tabs: tabPath, modern }) {
  const read = file => readEntry(path.join(path.dirname(archive), 'webview.asar'), 'webview/assets/async/' + file).toString();
  const part = (text, left, right, digest) => {
    const i = text.indexOf(left), j = text.indexOf(right, i);
    assert(i >= 0 && i === text.lastIndexOf(left) && j > i);
    const body = text.slice(i, j);
    assert.equal(require('node:crypto').createHash('sha256').update(body).digest('hex'), digest);
    return body;
  };
  const tabs = read(path.basename(tabPath));
  let menu, tabItems, row, pinItems;
  if (modern) {
    const pins = read('116919.3829c8d0e6.js');
    assert(pins.includes('fw=n("oHIl")') && tabs.includes('oHIl:(function(e,t,n){n.d(t,{w:()=>S,B:()=>w})'));
    assert(summary.includes('rZ=n("yC4g")'));
    menu = part(tabs,'function w({scope:e,controller:t,onBeginRename:r,tab:a,placement:l="tab-strip"', 'let S=s.Y({pin:',
      'cf9704ba13eef5f054b996d4f45f469979a9f8a0073148641ab12e183ca3f6eb');
    [tabItems] = ['17572.9df7305e94.js', '441098.820c0a34fc.js', '750220.4b3620f90d.js', '856776.c181ec9765.js'].map(name =>
      part(read(name), 'getContextMenuItems:(e,{content:t},{tab:r})=>{if("side-conversation"', ',getId:',
      'd096104d710310b1c343381d17d6507ef6750dbd326ecb42d8fb673fa89da98a'));
    row = part(summary,'getMenuItems:()=>rZ.getSideChatContextMenuItems(m,u.key,d)', '}',
      '96b7aa65c481294ba4271d142c41424522a61d24fd7a75dfff2e07466322b844');
    pinItems = part(pins,'l=async()=>(ea(),async function(e,t,n,a){let r=await function(e,t,n)', ',L[6]=ei',
      'f1395adf3d20ab7b8f4556e61cfd8106866d437324caff12c9d126afd60a8b03');
  } else {
    const pins = read('542412.b1f606efa5.js');
    assert(pins.includes('h6=n("zwGh")') && tabs.includes('zwGh:(function(e,t,n){n.d(t,{w:()=>O,B:()=>S})'));
    assert(summary.includes('r6=n("hy81")'));
    menu = part(tabs, 'function S({scope:e,controller:t,onBeginRename:r,tab:a,placement:o="tab-strip"', 'let O=l.Y({pin:',
      '116e29425984cc05cd1e842b3360ab2d220f1211c8de50773e53f0cfbc8e77dd');
    tabItems = part(read('272254.713eec41b3.js'), 'getContextMenuItems:(e,{content:t},{tab:a})=>{if("side-conversation"', ',getId:',
      '4a9635c751b61d02847436d0e2ed13d67e85924a2946737a3ce11f321130a8e6');
    row = part(summary, 'getMenuItems:()=>r6.getSideChatContextMenuItems(m,u.key,d)', '}',
      'd799729097f64c036972fe363ac158e9ee1e67013af0656db9b25b008e0a8146');
    pinItems = part(pins, 'd=async()=>{et();let e=await function(e,t,n){let a=e.get(fe.J,t)', ',R[6]=ea',
      'f58d14c30223af25944425ebe99d4b123b8bab5bb85830d854f4a7d9b2a58d83');
  }
  const loader = id => { assert.equal(id, modern ? 'yC4g' : 'hy81'); return mod; };
  loader.e = async id => assert.equal(id, modern ? 749312 : 601050);
  const content = { kind: 'side-conversation', persistent: true, conversationId: 'side', hostId: 'local' };
  const tabType = new Function('n', 'return ({kind:"side",' + tabItems + '})')(loader);
  const tab = { title: 'test', tabId: 'tab', props: { content }, tabType, renderPanel: () => {} };
  const controller = { presentedTabById$: 'presented', tabs$: 'tabs' };
  const pin = { tabId: tab.tabId, tabKind: tabType.kind };
  let attached = true;
  const inner = { get(key, id) {
    if (key === 'presented') return id === tab.tabId ? tab : null;
    if (key === 'tabs') return [tab];
    if (key === 'enabled') return true;
    if (key === 'workspace') return inner;
    if (key === 'suspended' || key === 'transfer') return false;
    return scope.get(key, id);
  } };
  const outer = { get(key) { return { pin, workspace: inner, ids: attached ? ['pinned'] : [] }[key]; } };
  const build = (src, env) => new Function(...Object.keys(env), src)(...Object.values(env));
  const canUse = { k: () => () => true };
  let top, pinned;
  if (modern) {
    top = build(menu + '; return w', { I: canUse, o: () => (items, f) => [items.filter(f), items.filter(x => !f(x))],
      b: { t: 'enabled' }, f: { _: 'workspace' }, y: { z: () => attached }, v: { a: 'transfer' },
      E: { U: () => true, n: () => true }, c: {}, S: {}, u: {}, s: { z: x => x } });
    pinned = build('let ' + pinItems + '; return l', { ea: () => {}, H: outer, M: 'pinned', ei: () => {}, X: () => {},
      fI: { _: 'suspended' }, f_: { I: 'workspace' }, fw: { B: top, w: {} }, fS: canUse, fE: { I: controller },
      fb: { Z: 'ids' }, fC: { J: 'pin' }, tU: {} });
  } else {
    top = build(menu + '; return S', { T: canUse, s: () => (items, f) => [items.filter(f), items.filter(x => !f(x))],
      f: { F: 'enabled' }, y: { W: 'workspace' }, E: { z: () => attached }, I: { t: 'transfer' },
      A: { U: () => true, n: () => true }, h: {}, O: {}, u: {}, l: { z: x => x } });
    pinned = build('let ' + pinItems + '; return d', { et: () => {}, G: outer, M: 'pinned', V: () => {},
      h4: { _: 'suspended' }, h5: { I: 'workspace' }, h6: { B: top, w: {} }, h7: canUse, h8: { I: controller },
      h9: { Z: 'ids' }, fe: { J: 'pin' }, eB: {}, ea: () => {} });
  }
  const saved = build('return ({' + row + '}).getMenuItems', { [modern ? 'rZ' : 'r6']: mod, m: inner, d: tab.title,
    u: { key: { hostId: content.hostId, threadId: content.conversationId } } });
  return { strip: () => top({ scope: inner, controller, tab }), saved, pinned, unpin: () => { attached = false; } };
}

async function test(archive) {
  const { plan, profile, tabs, from } = inspect(archive);
  const modern = profile === '26.1218.6710.0';
  const source = plan[2].bytes.toString();
  const edit = i => source.split('/*cwfp-routing-' + plan[2].version + '-' + i + '*/')[1].split('/*cwfp-end-' + i + '*/')[0];
  const menuSource = edit(1);
  assert(!menuSource.includes('openProviderDialog') && !menuSource.includes('showModal'));
  const choices = edit(0).slice(edit(0).indexOf('const cwfpRpc'), edit(0).indexOf(modern ? ';let eC=' : ';let ej='));
  const add = edit(1).slice(edit(1).indexOf(modern ? 'if(E===' : 'if(C==='), edit(1).indexOf(modern ? 'let eR' : 'let eL'));
  const args = modern ? 'r,t,j:C,O:L,o:a,C:E,e,D:V,b:v' : 'r,t,j,O,o,C,e,D,b';
  const factory = new Function('n', modern ? 'eg' : 'ep', 'l', modern ? 'Q' : 'Z',
    choices + ';return {api:cwfpMenu,items:({' + args + '})=>{const ee=[];' + add + 'return ee}}');
  const [rpcId, noticeId, local, icon, archiveId, remove, actions, map, history] = modern
    ? ['RwRR', 'mQOG', 'slS7', 'rz5u', 'zeOu', 'dlkQ', 'iNmZ', 'WflE', 'zkVd']
    : ['l00C', 'SGsN', 'kfGJ', 'ISAq', 'bVeK', 'WoQ8', 'kB0c', 'QEW4', 'R8kj'];
  const React = { createElement: (type, props, ...children) => ({ type, props: { ...props, children } }),
    cloneElement: (node, props, ...children) => React.createElement(node.type, { ...node.props, ...props }, ...children) };
  const { api, items } = factory(id => ({ PsLZ: React, [rpcId]: { u: 'rpc' }, [noticeId]: { I: 'notice' } })[id],
    { Y: () => 'swap' }, { z: x => x }, { f: 'local' });
  const calls = [], notices = [];
  let changes = 0;
  global.window = { dispatchEvent: e => { assert.equal(e.type, 'cwfp-provider-state-change'); changes++; } };
  const providers = [{ id: 'a', name: 'OpenAI', host: 'alpha.test' }, { id: 'b', name: 'OpenAI', host: 'beta.test' },
    { id: 'c', name: 'OpenAI', host: 'beta.test' }, { id: 'd', name: '<tag>{test}', host: 'custom.test' }];
  const data = { current: 'a', defaultId: 'b', effectiveId: 'b', follow: true, managed: false, providers };
  let fail = false;
  const rpc = { sendRequest: async (method, { __cwfpRouting: cmd }) => {
    assert.equal(method, 'modelProvider/list');
    assert(['get', 'route'].includes(cmd.op));
    calls.push(cmd);
    if (fail) throw Error(String(fail));
    if (cmd.op === 'route') {
      data.route = { mode: cmd.mode, original: 'a', provider: cmd.provider };
      data.effectiveId = cmd.mode === 'fixed' ? cmd.provider : cmd.mode === 'original' ? 'a' :
        cmd.mode === 'default' ? data.defaultId : data.parentProvider || (data.follow ? 'b' : 'a');
      data.current = data.effectiveId;
      data.phase = undefined;
    }
    return { __cwfpRouting: structuredClone(data) };
  } };
  let client = rpc;
  const r = { get: (key, host) => key === 'rpc' && host === 'local' ? { rpc: client } : { danger: x => notices.push(x) } };
  const t = { historyActions: 'enabled' };
  const base = { r, t, e: {}, C: 'local', o: 'sidebar', b: 'thread' };
  const sub = (snapshot, o = 'sidebar') => items({ ...base, t: { ...t, cwfpNative: snapshot }, o, D: o === 'header' })[0].submenu;
  const descriptor = sub()[0];
  assert.equal(descriptor.renderWithPresentation(() => {}).props.ctx.threadId, 'thread');
  assert.equal(sub(undefined, 'header')[0].id, 'cwfp-options');
  assert.deepEqual(calls, []);
  for (const blocked of [{ C: 'remote' }, { e: { historyAccess: 'shared' } }, { O: true }, { o: 'header' }, { j: true },
    ...[{ isArchived: true }, { isTeamTaskThread: true }, { parentConversationId: 'parent' },
      { historyActions: 'disabled' }].map(p => ({ t: { ...t, ...p } }))]) {
    assert.deepEqual(items({ ...base, ...blocked }), []);
  }
  const open = async () => sub(await api.native(() => rpc, 'thread'));
  const checked = list => {
    const selected = list.filter(o => o.checked || /^(立即切换|切换中|任务结束后切换|点击重试) · /.test(o.messageValues?.label));
    assert.equal(selected.length, 1);
    return selected[0].messageValues.label;
  };
  let menu = await open();
  assert.match(menu[0].messageValues.label, /当前使用 OpenAI.*alpha.test/);
  assert.match(checked(menu), /立即切换/);
  for (const [phase, label] of [['switching', '切换中'], ['queued', '任务结束后切换'],
    ['cold', '立即切换'], ['retry', '点击重试']]) {
    data.phase = phase;
    data.issue = phase === 'retry' ? 'window' : undefined;
    const snapshot = await open();
    assert(checked(snapshot).startsWith(label + ' · '));
    assert(!snapshot.some(o => o.checked || o.type === 'radio'));
    const row = snapshot.find(x => x.id === 'cwfp-choice-0');
    assert.equal(row.enabled, ['cold', 'retry'].includes(phase));
    if (phase === 'switching') assert(snapshot.every(o => !o.enabled));
    if (phase === 'queued') assert(snapshot.at(-1).enabled);
    if (phase === 'retry') assert.match(snapshot[0].messageValues.label, /其他窗口占用/);
    if (phase === 'cold') assert.match(snapshot[0].messageValues.label, /下次打开/);
  }
  delete data.phase;
  delete data.issue;
  console.log('PASS switching, queued, last-choice editing, cold apply and retry without a false check');
  assert(!menu.some(o => o.checked));
  assert.match(checked(menu), /跟随默认提供商.*beta.test.*b/);
  assert(menu.at(-1).messageValues.label.includes('<tag>{test}'));
  const c = menu.find(x => x.messageValues?.label.endsWith('beta.test · c'));
  await Promise.all([c.onSelect(), c.onSelect()]);
  assert.equal(changes, 1);
  assert.deepEqual(calls.filter(x => x.op === 'route'), [{ op: 'route', threadId: 'thread', mode: 'fixed', provider: 'c' }]);
  data.follow = false;
  menu = await open();
  assert.match(checked(menu), /beta.test · c$/);
  await menu.find(x => x.id === 'cwfp-choice-0').onSelect();
  assert.equal(data.effectiveId, 'a');
  assert(!checked(await open()).includes('待切换'));
  data.follow = true;
  await (await open()).find(x => x.id === 'cwfp-choice-1').onSelect();
  assert.equal(data.route.mode, 'original');
  data.follow = false;
  assert.match(checked(await open()), /固定到原提供商/);
  await (await open()).find(x => x.id === 'cwfp-choice-0').onSelect();
  assert.equal(data.route.mode, 'inherit');
  assert.equal(changes, 4);
  data.managed = true;
  menu = await open();
  assert(!menu.some(x => x.enabled));
  await menu.at(-1).onSelect();
  data.managed = false;
  menu = await open();
  client = {};
  await menu.at(-1).onSelect();
  client = rpc;
  fail = true;
  await menu.at(-1).onSelect();
  assert.equal(notices.length, 2);
  assert.equal(changes, 4);
  assert.equal((await open())[0].enabled, false);
  assert.equal(data.defaultId, 'b');
  assert.equal(data.follow, false);
  // Mount the actual inline items with synthetic hooks. Native and React
  // paths both redact unknown RPC content. Only a transient error retries.
  const mount = async () => {
    const states = [], effects = [];
    let index = 0;
    Object.assign(React, {
      useState(value) {
        const i = index++;
        if (!(i in states)) states[i] = value;
        return [states[i], update => { states[i] = typeof update === 'function' ? update(states[i]) : update; }];
      },
      useRef: () => ({ current: null }), useLayoutEffect() {}, useEffect: effect => effects.push(effect)
    });
    const list = descriptor.renderWithPresentation(opts => React.createElement('item', opts));
    const render = () => { index = 0; effects.length = 0; return list.type(list.props); };
    const cycle = async () => {
      render();
      const dispose = effects[0]();
      await new Promise(resolve => setImmediate(resolve));
      dispose();
      return render().props.children;
    };
    return { first: (await cycle())[0], cycle };
  };
  for (const [msg, visible, canRetry] of [
    ['子代理会话不支持切换提供商。', '子代理会话不支持切换提供商。', false],
    ['自动化任务不支持切换提供商。', '自动化任务不支持切换提供商。', false],
    ['归档会话请先取消归档。', '归档会话请先取消归档。', false],
    ['无法核实侧边聊天与主会话的关联', '无法核实侧聊所属的主会话', true],
    ['无法核实会话索引', '无法核实会话索引', true],
    ['upstream failure', '暂时无法读取提供商', true]
  ]) {
    fail = 'RPC: ' + msg + ' https://redacted.invalid/?token=never';
    const native = (await open())[0];
    assert(!native.enabled);
    assert.equal(native.messageValues.label, visible + (canRetry ? '，请重新打开菜单' : ''));
    const { first, cycle } = await mount();
    assert(!JSON.stringify(first).includes('redacted'));
    if (canRetry) {
      assert.equal(first.props['aria-label'], visible + ' · 点击重试');
      fail = false;
      let prevented = false;
      first.props.onSelect({ preventDefault() { prevented = true; } });
      assert(prevented);
      const result = await cycle();
      assert(result[1].some(item => item.props.textValue === '使用原提供商'));
    } else {
      assert.equal(first.props.role, 'status');
      assert.equal(first.props.title, visible);
      assert.equal(first.props.onSelect, undefined);
    }
  }
  console.log('PASS native and inline read errors, restricted rows, safe labels and successful in-place retry');
  fail = false;
  data.failed = true;
  data.route = { mode: 'fixed', original: 'a', provider: 'b' };
  data.effectiveId = 'b';
  const retry = (await open()).find(x => x.messageValues?.label.startsWith('点击重试 · '));
  assert(retry.enabled && !retry.checked);
  fail = '已保留原绑定 a https://redacted.invalid/?token=never';
  await retry.onSelect();
  assert.match(notices.at(-1), /已保留原绑定/);
  assert(!notices.at(-1).includes('redacted') && !notices.at(-1).includes('never'));
  fail = false;
  await retry.onSelect();
  assert.equal(changes, 5);
  assert.equal(calls.at(-1).provider, 'b');
  data.current = 'b';
  data.failed = false;
  const applied = (await open()).find(o => o.checked);
  assert(applied && !applied.messageValues.label.includes('待切换'));
  await applied.onSelect();
  assert.equal(changes, 5);
  const view = await (await mount()).cycle();
  const lines = view[3].props.children[0];
  assert.equal(lines.length, providers.length);
  const [body, adjust] = lines[1].props.children;
  assert.equal(body.props.children[0].props.textValue, 'OpenAI');
  assert.equal(adjust.type, 'button');
  assert.equal(adjust.props['data-cwfp-limit'], 'provider');
  assert.equal(adjust.props.disabled, false);
  const nativeLimits = (await open()).find(x => x.id === 'cwfp-context');
  assert.equal(nativeLimits.submenu.length, providers.length);
  const clock = global.requestAnimationFrame, doc = global.document;
  let scheduled = 0, stopped = 0, prevented = 0;
  const beforeSettings = calls.length;
  try {
    global.requestAnimationFrame = () => { scheduled++; };
    global.document = {};
    adjust.props.onClick({ preventDefault() { prevented++; }, stopPropagation() { stopped++; } });
    nativeLimits.submenu[1].onSelect();
    assert.equal(scheduled, 2);
    assert.equal(stopped, 1);
    assert.equal(prevented, 1);
    assert.equal(calls.length, beforeSettings);
  } finally { global.requestAnimationFrame = clock; global.document = doc; }
  console.log('PASS embedded context button opens separately from the provider radio and native action');
  // Load both complete side-chat factories. Both the argument shadowing the
  // loader and the existing item mapping matter to actual menu dispatch.
  for (const bundle of plan.slice(4)) {
    const text = bundle.bytes.toString();
    const moduleId = modern ? 'yC4g' : 'hy81';
    const start = text.indexOf(moduleId + '(e,t,');
    const end = text.indexOf('/*cwfp-end-1*/}})}', start);
    assert(start > 0 && end > start);
    const module = new Function('return ({' + text.slice(start, end + '/*cwfp-end-1*/}})}'.length) + '}).' + moduleId)();
    const mod = {}, previous = [];
    const requireChunk = key => ({
      PsLZ: React, [rpcId]: { u: 'rpc' }, [noticeId]: { I: 'notice' }, [local]: { f: 'local' }, [icon]: { Y: x => x },
      Wm8S: { z: x => x }, [archiveId]: { k: 'archive' }, [remove]: { x: 'delete' }, [actions]: { t: { archiveThread: {} } },
      [map]: { d: (_, item) => item }, [history]: { a: (_, key, { displayTitle }) => previous.push([key.threadId, displayTitle]),
        m: () => previous.push('archive'), F: () => previous.push('delete') }
    })[key];
    requireChunk.d = (exports, _, map) => Object.assign(exports, map);
    module({}, mod, requireChunk);
    const get = (hostId = 'local') => mod.getSideChatContextMenuItems(r, { hostId, threadId: 'side' }, 'Side');
    const ids = items => items.map(x => x.id);
    const upstream = ['rename-thread', 'lifecycle-separator', 'archive-thread', 'delete-thread'];
    assert.deepEqual(ids(get('remote')), upstream);
    const rows = get();
    assert.deepEqual(ids(rows), ['rename-thread', 'cwfp-provider', ...upstream.slice(1)]);
    assert(rows[1].beforePin && rows[1].icon.includes('<svg'));
    assert.equal(rows[1].message.defaultMessage, '会话提供商');
    assert.equal(rows[1].submenu[0].renderWithPresentation(() => {}).props.ctx.threadId, 'side');
    for (const i of [0, 3, 4]) rows[i].onSelect();
    assert.deepEqual(previous, [['side', 'Side'], 'archive', 'delete']);
    Object.assign(data, { current: 'a', follow: false, defaultId: 'a', route: null, parentProvider: 'b', effectiveId: 'b' });
    window.showNativeContextMenu = () => {};
    const baseline = calls.length;
    const native = async () => (await get())[1].submenu;
    const pending = await native();
    assert.match(checked(pending), /立即切换.*跟随主会话.*beta.test/);
    assert.match(pending[0].messageValues.label, /当前使用.*alpha.test/);
    assert.equal(pending[0].renderWithPresentation(() => {}).props.ctx.threadId, 'side');
    await pending.find(x => x.messageValues?.label.endsWith('beta.test · c')).onSelect();
    assert.equal(data.effectiveId, 'c');
    const fixed = await native();
    assert.match(checked(fixed), /beta.test · c$/);
    await fixed.find(x => x.id === 'cwfp-choice-0').onSelect();
    assert.equal(data.effectiveId, 'b');
    data.current = 'b';
    assert.match(checked(await native()), /^跟随主会话/);
    assert.equal(data.defaultId, 'a');
    assert.deepEqual(calls.slice(baseline).filter(c => c.op === 'route'), [
      { op: 'route', mode: 'fixed', threadId: 'side', provider: 'c' },
      { op: 'route', mode: 'inherit', threadId: 'side' }
    ]);
    assert(calls.slice(baseline).every(c => c.threadId === 'side'));
    fail = true;
    const unavailable = await get();
    assert.equal(unavailable[1].submenu[0].enabled, false);
    assert.deepEqual(ids(unavailable), ids(rows));
    fail = false;
    const surfaces = sideSurfaces(archive, mod, r, plan[5].bytes.toString(), { tabs, modern });
    const entry = rows => {
      const entries = rows.filter(x => x.id === 'cwfp-provider');
      assert.equal(entries.length, 1);
      return entries[0].submenu;
    };
    const strip = await surfaces.strip();
    assert.deepEqual(ids(strip).slice(0, 3), ['rename-thread', 'cwfp-provider', 'pin-content-tab']);
    assert(ids(strip).includes('close-tab'));
    const firstCall = calls.length;
    await entry(strip).find(x => x.messageValues?.label.endsWith('beta.test · c')).onSelect();
    const saved = await surfaces.saved();
    assert.deepEqual(ids(saved), ids(rows));
    assert.match(checked(entry(saved)), /beta.test · c$/);
    await entry(saved).find(x => x.id === 'cwfp-choice-1').onSelect();
    const pin = await surfaces.pinned();
    assert.deepEqual(ids(pin).slice(0, 4), ['unpin-content-tab', 'unpin-separator', 'rename-thread', 'cwfp-provider']);
    assert(ids(pin).includes('close-tab') && !ids(pin).includes('pin-content-tab'));
    assert.match(checked(entry(pin)), /跟随默认提供商.*alpha.test/);
    data.defaultId = 'b';
    data.effectiveId = data.current = 'b';
    assert.match(checked(entry(await surfaces.saved())), /^跟随默认提供商.*beta.test/);
    await entry(pin).find(x => x.id === 'cwfp-choice-2').onSelect();
    assert.match(checked(entry(await surfaces.saved())), /固定到原提供商/);
    await entry(pin).find(x => x.id === 'cwfp-choice-0').onSelect();
    assert.match(checked(entry(await surfaces.strip())), /^跟随主会话/);
    assert(calls.slice(firstCall).every(x => x.threadId === 'side'));
    assert.deepEqual(calls.slice(firstCall).filter(x => x.op === 'route').map(x => x.mode), ['fixed', 'default', 'original', 'inherit']);
    delete window.showNativeContextMenu;
    for (const openMenu of [surfaces.strip, surfaces.saved, surfaces.pinned]) {
      assert.equal(entry(await openMenu())[0].renderWithPresentation(() => {}).props.ctx.threadId, 'side');
    }
    surfaces.unpin();
    assert.deepEqual(ids(await surfaces.pinned()), ['unpin-content-tab']);
    console.log('PASS tab strip → summary → pinned sidebar → tab strip, same side id, native and in-app menus');
  }
  console.log('PASS both side-chat bundles, inline/native, original actions, pending, pin, inherit, remote guard and fallback');
  console.log('PASS ' + from + ': conversation submenu, host guards, unique check, native fallback, pins, retry and write scope');
}

if (require.main === module) test(process.argv[2]).catch(error => { console.error(error); process.exitCode = 1; });
module.exports = { test };
