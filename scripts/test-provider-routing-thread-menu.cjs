'use strict';

const assert = require('node:assert/strict');
const path = require('node:path');
const { profiles, transform, classify, readEntry } = require('./patch-provider-routing.cjs');

async function test(archive) {
  const plan = profiles.map(p => transform(p, readEntry(path.join(path.dirname(archive), p.archive), p.file)));
  const from = classify(plan);
  assert(from);
  const source = plan[2].bytes.toString();
  const edit = i => source.split('/*cwfp-routing-v6-' + i + '*/')[1].split('/*cwfp-end-' + i + '*/')[0];
  assert(!source.includes('openProviderDialog') && !source.includes('showModal'));
  const choices = edit(0).slice(edit(0).indexOf('const cwfpRpc'), edit(0).indexOf(';let ej='));
  const add = edit(1).slice(edit(1).indexOf('if(C==='), edit(1).indexOf('let eL'));
  const factory = new Function('n', 'ep', 'l', 'Z', choices + ';return {api:cwfpMenu,items:({r,t,j,O,o,C,e,D,b})=>{const ee=[];' + add + 'return ee}}');
  const React = { createElement: (type, props) => ({ type, props }) };
  const { api, items } = factory(id => ({ PsLZ: React, l00C: { u: 'rpc' }, SGsN: { I: 'notice' } })[id],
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
      data.effectiveId = cmd.mode === 'fixed' ? cmd.provider : cmd.mode === 'original' || !data.follow ? 'a' : 'b';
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
    const selected = list.filter(o => o.checked || o.messageValues?.label.startsWith('待切换 · '));
    assert.equal(selected.length, 1);
    return selected[0].messageValues.label;
  };
  let menu = await open();
  assert.match(menu[0].messageValues.label, /当前使用 OpenAI.*alpha.test/);
  assert.match(checked(menu), /待切换/);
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
  fail = false;
  data.failed = true;
  data.route = { mode: 'fixed', original: 'a', provider: 'b' };
  data.effectiveId = 'b';
  const retry = (await open()).find(x => x.messageValues?.label.startsWith('待切换 · '));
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
  console.log('PASS ' + from + ': conversation submenu, host guards, unique check, native fallback, pins, retry and write scope');
}

if (require.main === module) test(process.argv[2]).catch(error => { console.error(error); process.exitCode = 1; });
module.exports = { test };
