'use strict';

// Exercise the digest-checked settings component itself with a synthetic local
// scope. No Desktop connection, user settings or network is needed.
const path = require('node:path');
const assert = require('node:assert/strict');
const { inspect, readEntry } = require('./patch-provider-routing.cjs');
const { refreshProviders } = require('./provider-routing-menu.cjs');

function settingsScenario(source, options = {}) {
  const start = source.indexOf('const cwfpSettings=');
  const end = source.indexOf('function ev(e){let t=e?.requirements?.modelProvider', start);
  assert(start > 0 && end > start);
  const cache = { getQueryCache: () => ({ findAll: () => [] }), invalidateQueries: async () => {},
    getQueryData: () => snapshot };
  const providers = ['a', 'b', 'c'].map(id => ({ name: 'Same', host: id + '.example', id }));
  let selected = 'a', writes = 0, snapshot;
  const syncs = [];
  const snap = () => ({ requirements: {}, response: { layers: ['user'], config: { model_provider: selected,
    model_providers: { a: {}, b: {}, c: {} } } }, authMode: 'apiKey' });
  snapshot = snap();
  const client = { rpc: { async sendRequest(method, params) {
    assert.equal(method, 'modelProvider/list');
    const command = params.__cwfpRouting;
    if (command.op === 'syncDefault') syncs.push(command.provider);
    if (command.op === 'default') { selected = command.provider; snapshot = snap(); }
    return { __cwfpRouting: { defaultId: options.wrongTarget ? 'a' : selected,
      providers, managed: !!options.managed } };
  } } };
  const state = new Map([['client', client], ['original', null], ['edited', !!options.edited]]);
  const scope = { queryClient: cache, get: key => state.get(key), set: (key, host, value) => state.set(key, value) };
  const O = {
    S: class extends Error {},
    async W(current, host, edits, version) {
      assert.equal(current, scope);
      assert.equal(version, 'user');
      assert.deepEqual(edits, [{ keyPath: 'model_provider', value: 'b', mergeStrategy: 'replace' }]);
      writes++;
      if (options.fail) throw Error('save failed');
      selected = edits[0].value;
      snapshot = snap();
      if (options.auth) snapshot.authMode = 'changed';
      if (options.gateway) snapshot.response.config.model_providers.b.url = 'changed';
    },
    async Q() {
      if (options.disconnect) throw Error('no readback');
      if (options.reconnect) state.set('client', { ...client });
      return snapshot;
    }
  };
  const mount = (type, props) => props;
  const injected = {
    n: { c: size => Array(size).fill(Symbol.for('react.memo_cache_sentinel')) },
    a: { jsx: mount, jsxs: mount }, c: { useState: initial => [initial, () => {}], useRef: current => ({ current }) },
    r: { g: () => scope, _: key => key === 'gateways' ? { data: snapshot, refetch: async () => {} } :
      key === 'extra' ? {} : state.get(key) },
    T: { u: 'client' }, R: { o: 'gateways' }, ew: 'extra', eh: 'original', ex: 'edited',
    h: {}, g: {}, i: { j: () => cache }, u: { Ic: () => null }, o: { J: () => false },
    w: { f: 'local' }, O, I: { h: () => providers, e: () => !!options.managed },
    z: { I: () => options.testMismatch ? { data: { configurationKey: 'changed' } } : {} },
    ev: () => 'current', Y: () => ({}), f: { Q: layers => layers[0] }, $: 'busy', em: null, y: {}, b: { E: () => false }
  };
  if (source.includes('function ej(e){let t,s,l,x,j,v,_,C,S,A,I,T,O,L,D,W,F,B,Y=')) {
    Object.assign(injected, { E: injected.T, K: injected.R, P: O, N: injected.I, q: injected.z,
      U: injected.Y, Q: 'busy', R: {}, M: {}, p: {}, z: {} });
  }
  const { render, quick } = new Function(...Object.keys(injected), source.slice(start, end) +
    ';return {render:ej,quick:typeof cwfpRequest==="function"?cwfpRequest:null}')(...Object.values(injected));
  const view = () => render({ hostId: options.remote ? 'remote' : 'local' });
  return { view, syncs, manual: async () => {
    view().onSelect('b');
    await new Promise(resolve => setImmediate(resolve));
    assert.equal(writes, options.managed ? 0 : 1);
    return view();
  }, quick: async provider => {
    if (quick) await quick(client.rpc, { op: 'default', provider });
    else { selected = provider; snapshot = snap(); }
    return view();
  } };
}

// Check the rendered 6710 sidebar entry and the native rows surrounding it.
function testFooter(profile) {
  const fragment = profile.edits[0][1].split('function tR(e)')[0];
  const insertion = profile.edits[1][1];
  const React = {
    createElement: (type, props, ...children) => ({ type, props, children }),
    useState: s => [s, () => {}], useRef: current => ({ current }), useEffect: () => {}, Fragment: 'fragment'
  };
  const menu = { Section: 1, CheckboxItem: 2, Separator: 3, FlyoutSubmenuItem: 4 };
  const jsx = (type, props) => ({ type, props });
  const loader = id => { assert.equal(id, 'RwRR'); return { u: 'client' }; };
  const client = { rpc: {} }, cache = {};
  const scopeApi = {
    g(id) { assert.equal(id, 'scope'); return { queryClient: cache }; },
    _(key, host) { assert.equal(key, 'client'); assert.equal(host, 'local'); return client; }
  };
  const factory = new Function('x', 'z', 'f', '$', 'eF', 'n', 'l', 'O', fragment +
    ';return {footer:CwfpFooter,rows:CwfpRows,render:(eK,tf,n_,nv)=>({' + insertion + '})}');
  const { footer, rows, render } = factory(React, { m: menu, t: () => {} }, scopeApi, { u: 'scope' },
    { f: 'local' }, loader, { jsx, jsxs: jsx, Fragment: 'fragment' }, { I: Symbol() });
  assert.equal(render(null, true, 'usage', 'invite').usageItems, 'usage');
  assert.equal(render({}, false, 'usage', 'invite').usageItems, 'usage');
  const result = render({ modelProviderName: 'a' }, true, 'usage', 'invite');
  assert.equal(result.usageItems.props.children[1], 'usage');
  assert.equal(result.workspaceInviteItem, 'invite');
  assert.equal(result.usageItems.props.children[0].type, footer);
  assert.equal(footer().type, rows);
  const props = footer().props;
  assert.equal(props.client, client);
  assert.equal(props.cache, cache);
  assert.equal(props.host, 'local');
  const out = rows(props);
  assert.equal(out.children[0].props.label, '默认提供商');
  assert.equal(out.children[1].children[0], '统一使用默认提供商');
  assert.equal(out.children[2].children[0], '模型上下文设置');
  assert.equal(out.children[3].children[0], '启用模型特调');
  assert.equal(out.children[3].props.indicator, 'switch');
  const states = [{ contextRevision: 2, contextEnabled: false, providers: [{ id: 'a', name: 'Same' }], defaultId: 'a' }];
  let index = 0;
  React.useState = initial => {
    const i = index++;
    if (!(i in states)) states[i] = initial;
    return [states[i], v => { states[i] = v; }];
  };
  const issued = [];
  client.rpc.sendRequest = (method, params) => {
    issued.push(params.__cwfpRouting);
    return Promise.resolve({ __cwfpRouting: { contextRevision: 3, contextEnabled: true } });
  };
  const loaded = rows({ ...props, notify: () => {} });
  const section = loaded.children[0].children[0].children[0];
  assert.equal(section.children[0][0].children[1].props['data-cwfp-limit'], 'provider');
  loaded.children[3].props.onSelect({preventDefault() {}});
  assert.deepEqual(issued, [{ op: 'contextToggle', enabled: true, revision: 2 }]);
  console.log('PASS embedded footer visibility, scope, usage, workspace invite and labels');
}

async function testMenu(archive) {
  const { plan, profile } = inspect(archive);
  if (profile === '26.1218.6710.0') testFooter(plan[3]);
  const original = readEntry(path.join(path.dirname(archive), plan[1].archive), plan[1].file);
  if (plan[1].v2) {
    const old = settingsScenario(original.toString());
    assert.equal((await old.manual()).restartRequired, true);
    assert.equal((await old.quick('c')).restartRequired, true);
    console.log('PASS reproduced native selection then quick switch restart banner on prior UI');
  }
  const source = plan[1].bytes.toString();
  for (const id of ['c', 'b', 'a']) {
    const s = settingsScenario(source);
    assert.equal(s.view().restartRequired, false);
    assert.equal((await s.manual()).restartRequired, false);
    assert.deepEqual(s.syncs, ['b']);
    const result = await s.quick(id);
    assert.equal(result.selectedProvider, id);
    assert.equal(result.restartRequired, false);
  }
  for (const flag of ['edited', 'gateway', 'auth', 'disconnect', 'reconnect', 'wrongTarget', 'remote', 'testMismatch']) {
    const s = settingsScenario(source, { [flag]: true });
    assert.equal((await s.manual()).restartRequired, true, flag);
    if (flag !== 'testMismatch') assert.deepEqual(s.syncs, [], flag);
    assert.equal((await s.quick('c')).restartRequired, true, flag);
  }
  assert.equal((await settingsScenario(source, { managed: true }).manual()).selectedProvider, 'a');
  assert.equal((await settingsScenario(source, { fail: true }).manual()).selectedProvider, 'a');
  const calls = [];
  await refreshProviders({ invalidateQueries: async q => calls.push(q) }, 'local');
  assert.deepEqual(calls.map(c => c.queryKey), [['config'], ['user-saved-config', 'local']]);
  assert.equal(calls[0].predicate({ queryKey: ['config', 'gateways', 'local'] }), true);
  assert.equal(calls[0].predicate({ queryKey: ['config', 'gateways', 'remote'] }), false);
  console.log('PASS native settings A to B then C/B/A, conservative restart checks and scoped refresh');
}

module.exports = { testMenu };
if (require.main === module) testMenu(process.argv[2]).catch(e => { console.error(e); process.exitCode = 1; });
