'use strict';

// A local bridge fixture runs the snippets that actually ship in the ASAR.
// No Desktop process, credentials, network, or real user database is used.
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const { DatabaseSync } = require('node:sqlite');
const { randomUUID } = require('node:crypto');
const { profiles, profilesForVersion, transform, readEntry } = require('./patch-provider-routing.cjs');
const { createRoutingView, routingRequest } = require('./provider-routing-ui.cjs');

function installFixture(host, modern = false) {
  const [bridge] = modern ? profilesForVersion('26.1218.6710.0') : profiles;
  const [[, queue], [, internal], [, response]] = bridge.edits;
  const install = new Function('require', modern ? 'dU' : 'u6', modern ? 'dA' : 'uV', queue + 'e});Object.assign(this,{' +
    'sendInternalRequest(e,t){' + internal +
    'return n?n.then(r=>this.dispatchInternalRequest(r,t)):this.dispatchInternalRequest(e,t)},' +
    response + 'return e}});');
  install.call(host, require, class Queue { constructor(o) { Object.assign(this, o); } }, String);
}
// Optional live-format test. Use the exact, digest-pinned serializer shipped
// in the supported desktop build with synthetic data only.
function desktopSerializer(archive) {
  const source = readEntry(archive, profiles[0].file).toString('utf8');
  const signature = '(e,t,r){"use strict";let n,i=Symbol("workers-module");';
  const modern = source.includes('15419' + signature);
  const id = modern ? '15419' : '19821';
  const start = source.indexOf(id + signature);
  assert(start > 0);
  const length = source.slice(start).search(/\},[0-9]{2,6}\(e,t,r\)\{/);
  assert(length > 0);
  const moduleText = source.slice(start, start + length + 1);
  const digest = require('node:crypto').createHash('sha256').update(moduleText).digest('hex');
  assert.equal(digest, modern ? 'fc971e6bc614027bb27d92b87efd0f2c0827a694a6d967cf4de82e9f05d70964' :
    '93e2eabdc8fe6419540aefe07670e9955f404febaf24a70810fd0fc37515c4f7');
  const wire = {};
  new Function('return ({' + moduleText + '})[' + id + ']')()({}, wire, { d(t, _, exports) { Object.assign(t, exports); } });
  const testRow = Object.assign(Object.create(null), { original: 'a', mode: 'inherit', provider: null });
  assert.throws(() => wire.l({ route: testRow }), /Cannot serialize value/);
  return { serialize: wire.l, modern };
}
function assertWireData(value) {
  if (value == null || typeof value !== 'object') return;
  assert.equal(Object.getPrototypeOf(value), Array.isArray(value) ? Array.prototype : Object.prototype,
    'Desktop RPC requires plain objects and arrays');
  for (const nested of Object.values(value)) assertWireData(nested);
}
async function exercise(home, { serialize, modern }) {
  const id = randomUUID();
  const rollout = path.join(home, 'rollout-' + id + '.jsonl');
  const db = new DatabaseSync(path.join(home, 'state_5.sqlite'));
  db.exec('CREATE TABLE threads(id TEXT PRIMARY KEY,model_provider TEXT,archived INTEGER,rollout_path TEXT,attached_thread_parent_id TEXT)');
  db.prepare("INSERT INTO threads VALUES(?,'a',0,?,NULL)").run(id, rollout);
  db.exec("ALTER TABLE threads ADD COLUMN source TEXT DEFAULT 'vscode';" +
    "ALTER TABLE threads ADD COLUMN thread_source TEXT DEFAULT 'user';" +
    'ALTER TABLE threads ADD COLUMN agent_role TEXT;ALTER TABLE threads ADD COLUMN agent_nickname TEXT;' +
    'ALTER TABLE threads ADD COLUMN agent_path TEXT;CREATE TABLE thread_spawn_edges(child_thread_id TEXT PRIMARY KEY)');
  const provider = () => db.prepare('SELECT model_provider FROM threads').get().model_provider;
  const list = { canChangeDefault: true, defaultProviderId: 'b',
    data: ['a', 'b'].map(id => ({ id, name: 'Same', baseUrl: 'https://same.test:8443/private/' + id + '?ignored', settings: { private: 'must stay local' } })) };
  const thread = { id, path: rollout, source: 'vscode', threadSource: 'user' };
  const calls = [];
  const parents = new Map();
  let lastResume, onParent, observe, onUnload;
  let active = false, loaded = true, failResume = false, retired = false;
  let forcedStatus, flags = [], turnReads = 0, afterRead;
  let lastTurn = () => ({ id: 'one', status: 'failed' });
  const host = {
    isLocal: true, hostId: 'local', initializedPlatformFamily: 'windows', initializedCodexHome: home,
    isEphemeralThreadId: () => false, sharedThreadIds: new Set(), subagentThreadIds: new Set(),
    captureRequestLifetime: () => () => assert(!retired, 'retired'),
    registerInternalNotificationHandler: (fn, opts) => {
      assert(opts.methods.includes('turn/completed') && opts.methods.includes('thread/status/changed'));
      observe = fn;
    },
    getUserSavedConfiguration: async () => ({ sqlite_home: home }),
    options: { prepareDesktopRequest: e => e.method.startsWith('thread/') ? Promise.resolve(e) : undefined },
    dispatchInternalRequest: async (e, opts) => {
      calls.push(e.method);
      const p = e.params;
      let result;
      switch (e.method) {
        case 'modelProvider/list':
          assert(!p.__cwfpRouting);
          result = list;
          break;
        case 'modelProvider/default/set':
          list.defaultProviderId = p.providerId;
          result = { status: 'ok' };
          break;
        case 'thread/read':
          if (p.threadId !== id) {
            const parent = parents.get(p.threadId);
            if (!parent) throw Error('private parent data');
            result = { thread: { ...parent } };
            onParent?.();
            break;
          }
          result = { thread: { ...thread, modelProvider: provider(),
            status: { type: active ? 'active' : forcedStatus || (loaded ? 'idle' : 'notLoaded'), activeFlags: flags } } };
          break;
        case 'thread/turns/list':
          assert.deepEqual(p, { threadId: id, sortDirection: 'desc', limit: 1, itemsView: 'notLoaded' });
          const turn = lastTurn(++turnReads);
          result = { data: turn ? [turn] : [] };
          afterRead?.(turnReads);
          break;
        case 'thread/loaded/list':
          result = !p.cursor ? { data: [], nextCursor: 'next' } : { data: loaded ? [id] : [] };
          break;
        case 'thread/unsubscribe':
          assert(loaded && !active);
          if (onUnload) await onUnload();
          loaded = false;
          result = { status: 'unsubscribed' };
          break;
        case 'thread/resume':
          if (opts?.cwfpRoutingInternal) {
            assert.equal(p.config.thread_unload_delay_secs, 0);
            if (failResume && (p.modelProvider === 'b' || failResume === 'both')) {
              throw Error('resume failed: https://redacted.invalid/?token=never');
            }
            lastResume = p;
            forcedStatus = undefined;
            assert.equal(provider(), p.modelProvider);
            loaded = true;
          }
          result = opts?.cwfpRoutingInternal ? { thread: { ...thread, modelProvider: provider() } } : p;
          break;
        default: result = p;
      }
      return host.deliverResponse({ id: e.id, result });
    }
  };
  installFixture(host, modern);
  let seq = 0;
  const req = (method, params) => ({ method, params, id: ++seq });
  const internal = async (method, params) => (await host.sendInternalRequest(req(method, params))).result;
  const queue = async e => host.clientRequestQueue.prepareDesktopRequest(e, false) ?? e;
  const rpc = { sendRequest: internal };
  const control = async cmd => {
    const reply = await routingRequest(rpc, cmd);
    const envelope = { result: { __cwfpRouting: reply } };
    if (serialize) serialize(envelope);
    assertWireData(envelope);
    return reply;
  };
  const user = req('turn/start', { threadId: id });
  const start = req('thread/start', { request: { config: { model: 'm' }, threadSource: 'user' }, extra: 42 });
  const basic = await control({ op: 'get' });
  assert.deepEqual(basic.providers, ['a', 'b'].map(id => ({ id, name: 'Same', host: 'same.test:8443' })));
  assert(!basic.follow && !basic.exceptionCount);
  assert.equal((await control({ op: 'get', threadId: id })).effectiveId, 'a');
  assert.equal((await control({ op: 'default', provider: 'a' })).defaultId, 'a');
  assert.equal((await control({ op: 'default', provider: 'b' })).defaultId, 'b');
  assert.equal((await control({ op: 'get', threadId: id })).effectiveId, 'a');
  assert(!fs.existsSync(path.join(home, 'cwfp-provider-routing-v1.sqlite')));
  assert.equal(host.clientRequestQueue.prepareDesktopRequest(req('config/read', {})), undefined);
  assert.equal(await queue(user), user);
  assert.deepEqual((await queue(start)).params.request.config, { model: 'm', thread_unload_delay_secs: 0 });
  assert.equal((await queue(start)).params.request.modelProvider, undefined);
  const probe = await queue(req('modelProvider/list', { __cwfpRouting: { op: 'get' } }));
  assert.deepEqual(probe.params, {});
  assert.equal((await host.dispatchInternalRequest(probe)).result.__cwfpRouting.defaultId, 'b');
  assert.equal((await host.dispatchInternalRequest(probe)).result.__cwfpRouting, undefined);
  console.log('PASS embedded queue, extension bridge, native pass-through and matching replies');

  list.canChangeDefault = false;
  await assert.rejects(control({ op: 'policy', follow: true }), /受管理/);
  list.canChangeDefault = true;
  loaded = false;
  await control({ op: 'policy', follow: true });
  assert.equal(provider(), 'a', 'global change left unloaded history intact');
  loaded = true;
  const started = await internal(start.method, start.params);
  assert.equal(started.request.modelProvider, 'b');
  assert.equal(started.extra, 42);
  host.isLocal = false;
  assert.equal(await queue(user), user);
  await assert.rejects(control({ op: 'get' }), /本地 Windows/);
  host.isLocal = true;
  for (const set of [host.sharedThreadIds, host.subagentThreadIds]) {
    set.add(id);
    assert.equal(await queue(user), user);
    await assert.rejects(control({ op: 'get', threadId: id }), set === host.sharedThreadIds ? /共享会话/ : /子代理/);
    set.clear();
  }
  for (const key of ['parentThreadId', 'attachedToThreadId', 'agentRole', 'ephemeral', 'archived']) {
    thread[key] = true;
    assert.equal(await queue(user), user);
    delete thread[key];
  }
  const fresh = { threadSource: 'agent_created_thread', modelProvider: 'a', config: { model: 'm' } };
  assert.deepEqual(await internal('thread/start', fresh), { ...fresh, config: { model: 'm', thread_unload_delay_secs: 0 } });
  for (const params of [{ ephemeral: true }, { threadSource: 'automation' }, { history: [] },
    { ...fresh, parentThreadId: randomUUID() }, { ...fresh, ephemeral: true }, { ...fresh, agentRole: 'worker' },
    { ...fresh, attachedToThreadId: id }, { ...fresh, turnTrigger: 'automation_cron' },
    { responsesapiClientMetadata: { source: 'automation_heartbeat' } }, { turnTrigger: 'automation_cron_test' }]) {
    const ignored = req('thread/start', params);
    assert.equal(await queue(ignored), ignored);
  }
  const readOne = () => control({ op: 'get', threadId: id });
  const denied = async pattern => {
    await assert.rejects(readOne(), pattern);
    await assert.rejects(control({ op: 'route', threadId: id, mode: 'fixed', provider: 'b' }), pattern);
    assert.equal(await queue(user), user);
  };
  for (const [value, reason] of [['subagent', /子代理/], ['automation_cron', /自动化任务/], ['unknown', /此类会话/]]) {
    thread.threadSource = value;
    await denied(reason);
  }
  Object.assign(thread, { threadSource: 'agent_created_thread', ephemeral: false, forkedFromId: randomUUID() });
  await assert.rejects(readOne(), /索引/);
  db.exec("UPDATE threads SET thread_source='agent_created_thread'");
  assert.equal((await readOne()).effectiveId, 'b');
  for (const [key, value, reason] of [
    ['parentThreadId', randomUUID(), /子代理/], ['agentPath', 'root', /子代理/], ['agentNickname', 'child', /子代理/],
    ['agentRole', 'test', /子代理/], ['attachedToThreadId', randomUUID(), /关联/], ['ephemeral', true, /临时会话/],
    ['path', null, /尚未保存/], ['archived', true, /归档/], ['source', 'exec', /来源/]
  ]) {
    const original = thread[key];
    thread[key] = value;
    await denied(reason);
    thread[key] = original;
  }
  db.prepare('INSERT INTO thread_spawn_edges VALUES(?)').run(id);
  await denied(/子代理/);
  db.exec('DELETE FROM thread_spawn_edges');
  for (const [key, value, reason] of [['archived', 1, /归档/], ['agent_path', 'root', /子代理/],
    ['agent_role', 'child', /子代理/], ['agent_nickname', 'child', /子代理/], ['attached_thread_parent_id', randomUUID(), /关联/]]) {
    const set = db.prepare('UPDATE threads SET ' + key + '=?');
    set.run(value);
    await denied(reason);
    set.run(key === 'archived' ? 0 : null);
  }
  for (const params of [{ threadSource: 'automation' }, { turnTrigger: 'automation' },
    { responsesapiClientMetadata: { source: 'automation_heartbeat' } }]) {
    const ignored = req('turn/start', { threadId: id, ...params });
    assert.equal(await queue(ignored), ignored);
  }
  db.prepare('UPDATE threads SET rollout_path=?').run(rollout + '.other');
  await assert.rejects(readOne(), /索引/);
  await assert.rejects(queue(user), /索引/);
  db.prepare("UPDATE threads SET rollout_path=?,thread_source='user'").run(rollout);
  Object.assign(thread, { threadSource: 'user' });
  delete thread.ephemeral;
  delete thread.forkedFromId;
  assert.equal((await readOne()).route, null);
  console.log('PASS independent created main, saved identity, spawn edges, restricted sources, index drift and no rejected writes');
  const auto = req('turn/addUserMessage', { threadId: id, responsesapiClientMetadata: { source: 'automation' } });
  assert.equal(await queue(auto), auto);
  await assert.rejects(internal('thread/resume', { request: { threadId: id, path: rollout + '.other' } }), /路径/);
  assert(!calls.includes('thread/unsubscribe'));
  console.log('PASS managed, remote, shared, agent, automation, transient, archive and path exclusions');

  active = true;
  await assert.rejects(internal('turn/addUserMessage', user.params), /正在运行/);
  for (const method of ['thread/queue/add', 'thread/queue/start']) {
    await assert.rejects(internal(method, user.params), /正在运行/);
    assert(!calls.includes(method));
  }
  assert(!calls.includes('turn/addUserMessage') && loaded);
  active = false;
  const b = list.data.pop();
  await assert.rejects(queue(user), /不可用/);
  await assert.rejects(control({ op: 'route', threadId: id, mode: 'fixed', provider: 'b' }), /不可用/);
  list.data.push(b);
  assert(!calls.includes('thread/unsubscribe'));
  failResume = true;
  await assert.rejects(queue(user), e => /已保留原绑定/.test(e.message) && !/redacted|never/.test(e.message));
  assert(loaded && provider() === 'a');
  failResume = false;
  const both = await Promise.allSettled([queue(user), queue(user)]);
  assert.equal(both.filter(x => x.status === 'fulfilled').length, 1);
  assert.match(both.find(x => x.status === 'rejected').reason.message, /正在切换/);
  assert(loaded && provider() === 'b');
  active = true;
  for (const method of ['thread/queue/add', 'thread/queue/start']) {
    await internal(method, user.params);
    assert(calls.includes(method));
  }
  active = false;
  assert.equal((await control({ op: 'get', threadId: id })).route.original, 'a');
  const saved = await control({ op: 'get', threadId: id });
  assert.deepEqual(saved.route, { original: 'a', mode: 'inherit', provider: null });
  assert.equal(saved.effectiveId, 'b');
  const original = await control({ op: 'route', threadId: id, mode: 'original' });
  assert.deepEqual(original.route, { original: 'a', mode: 'original', provider: null });
  assert.equal((await control({ op: 'get', threadId: id })).effectiveId, 'a');
  const fixed = await control({ op: 'route', threadId: id, mode: 'fixed', provider: 'a' });
  assert.deepEqual(fixed.route, { original: 'a', mode: 'fixed', provider: 'a' });
  assert.deepEqual((await control({ op: 'get', threadId: id })).route, fixed.route);
  assert.equal((await control({ op: 'get' })).exceptionCount, 1);
  await control({ op: 'policy', follow: false });
  assert.equal((await control({ op: 'get', threadId: id })).effectiveId, 'a');
  await control({ op: 'policy', follow: true });
  assert.equal((await control({ op: 'get', threadId: id })).effectiveId, 'a');
  // A v1 user with paused assignments must not start sending to them on upgrade.
  const policyDb = new DatabaseSync(path.join(home, 'cwfp-provider-routing-v1.sqlite'));
  policyDb.exec('UPDATE policy SET allow_pins=0');
  policyDb.close();
  assert.equal((await control({ op: 'get', threadId: id })).effectiveId, 'b');
  assert.equal((await control({ op: 'get' })).exceptionCount, 0);
  await internal('turn/addUserMessage', user.params);
  assert.equal(provider(), 'b');
  await control({ op: 'policy', follow: true });
  assert.equal((await control({ op: 'get', threadId: id })).effectiveId, 'b');
  await control({ op: 'route', threadId: id, mode: 'fixed', provider: 'a' });
  const wrapped = await internal('thread/resume', { request: { threadId: id, path: rollout }, replayPendingItems: true });
  assert(wrapped.replayPendingItems && wrapped.request.modelProvider === 'a');
  await control({ op: 'route', threadId: id, mode: 'inherit' });
  await internal('turn/addUserMessage', user.params);
  assert.equal(provider(), 'b');
  await control({ op: 'restoreAll' });
  assert.equal(provider(), 'a', 'restore loaded bindings before sending');
  await queue(user);
  assert.equal(provider(), 'a');
  assert.equal((await control({ op: 'get', threadId: id })).route, null);
  const ui = createRoutingView(routingRequest);
  const showsA = ui.describe(basic.providers, 'a');
  assert(showsA.full.includes('same.test:8443') && showsA.full.endsWith(' · a'));
  assert(!showsA.full.includes('private') && !showsA.full.includes('ignored'));
  assert(ui.describe(basic.providers, 'retired').missing);
  const current = () => control({ op: 'get', threadId: id });
  await control({ op: 'route', threadId: id, mode: 'fixed', provider: 'b' });
  assert.equal((await current()).effectiveId, 'b');
  await internal('turn/addUserMessage', user.params);
  assert.equal(provider(), 'b');
  await control({ op: 'default', provider: 'a' });
  assert.equal((await current()).effectiveId, 'b');
  await control({ op: 'route', threadId: id, mode: 'inherit' });
  assert.equal((await current()).effectiveId, 'a');
  await internal('turn/addUserMessage', user.params);
  assert.equal(provider(), 'a');
  await assert.rejects(routingRequest({ sendRequest: async () => ({}) }, { op: 'get' }), /配套/);
  const pin = () => control({ op: 'route', threadId: id, mode: 'fixed', provider: 'b' });
  const count = method => calls.filter(m => m === method).length;
  const sent = () => ['turn/start', 'turn/addUserMessage', 'thread/queue/add', 'thread/queue/start'].map(count);
  const before = sent();
  const stopped = count('thread/unsubscribe');
  const finished = () => ({ id: 'one', status: 'failed' });
  forcedStatus = 'systemError';
  for (const status of ['inProgress', 'unknown', null, 'empty', 'noId', 'rpcError', 'changed']) {
    turnReads = 0;
    lastTurn = n => {
      if (status === 'rpcError') throw Error('private details');
      if (status === 'empty') return null;
      if (status === 'noId') return { status: 'failed' };
      if (status === 'changed') return { id: String(n), status: 'completed' };
      return { id: 'one', status };
    };
    if (status === 'inProgress') assert.equal((await pin()).phase, 'queued');
    else await assert.rejects(pin(), /无法确认/);
    assert.equal(provider(), 'a');
    assert.equal(count('thread/unsubscribe'), stopped);
  }
  lastTurn = finished;
  flags = ['waitingOnApproval'];
  assert.equal((await pin()).phase, 'queued');
  flags = [];
  for (const n of [1, 2]) {
    turnReads = 0;
    afterRead = k => { if (n === k) active = true; };
    assert.equal((await pin()).phase, 'queued');
    assert(loaded && provider() === 'a');
    active = false;
    afterRead = undefined;
  }
  forcedStatus = 'unknown';
  await assert.rejects(internal('turn/addUserMessage', user.params), /无法确认/);
  assert.equal(count('thread/unsubscribe'), stopped);
  assert.deepEqual(sent(), before);
  forcedStatus = 'systemError';
  failResume = true;
  const failed = await Promise.allSettled([pin(), internal('turn/addUserMessage', user.params)]);
  assert(failed.every(x => x.status === 'rejected' && /已保留原绑定/.test(x.reason.message) &&
    !/redacted|never/.test(x.reason.message)));
  assert(loaded && provider() === 'a');
  assert.deepEqual(sent(), before);
  const pending = await current();
  assert(pending.current === 'a' && pending.effectiveId === 'b');
  assert.equal(pending.phase, 'retry');
  assert.equal(pending.issue, 'failed');
  failResume = false;
  forcedStatus = 'systemError';
  lastTurn = () => ({ id: 'two', status: 'interrupted' });
  const [rebound] = await Promise.all([pin(), internal('turn/addUserMessage', user.params)]);
  assert(!rebound.failed && rebound.current === 'b' && rebound.effectiveId === 'b');
  assert.equal(provider(), 'b');
  before[1]++;
  assert.deepEqual(sent(), before);
  await control({ op: 'route', threadId: id, mode: 'original' });
  forcedStatus = 'systemError';
  lastTurn = () => ({ id: 'three', status: 'completed' });
  await internal('thread/queue/start', user.params);
  assert.equal(provider(), 'a');
  before[3]++;
  assert.deepEqual(sent(), before);
  forcedStatus = 'systemError';
  failResume = 'both';
  await assert.rejects(pin(), /自动恢复未完成/);
  assert.equal(provider(), 'a');
  assert.deepEqual(sent(), before);
  failResume = false;
  forcedStatus = undefined;
  console.log('PASS failed, interrupted, completed, missing, unknown, busy, turn drift, active flags, rollback, retry and queue');
  retired = true;
  await assert.rejects(queue(user), /retired/);
  retired = false;
  console.log('PASS busy, missing target, rollback, concurrent sends, wrapped resume, paused pins and live restore');

  await control({ op: 'restoreAll' });
  await queue(user);
  const noReplay = sent();
  // Probe progress before allowing the native core to release the thread.
  let release;
  const releasing = new Promise(resolve => {
    onUnload = () => new Promise(done => { release = done; resolve(); });
  });
  const switching = pin();
  await releasing;
  const progress = await current();
  assert.equal(progress.phase, 'switching');
  assert.equal(progress.current, 'a');
  assert.equal(progress.effectiveId, 'b');
  onUnload = null;
  release();
  assert.equal((await switching).current, 'b');
  assert.equal((await current()).phase, undefined);
  const originalRule = () => control({ op: 'route', mode: 'original', threadId: id });
  const complete = (method = 'turn/completed') => observe({ method, params: { threadId: id, status: { type: 'idle' } } });
  const waitFor = async predicate => {
    for (let i = 0; i < 100; ++i) {
      await new Promise(resolve => setTimeout(resolve, 10));
      if (await predicate()) return;
    }
    assert.fail('expected an automatic transition');
  };
  active = true;
  assert.equal((await originalRule()).phase, 'queued');
  assert.equal((await pin()).phase, undefined);
  active = false;
  complete();
  await new Promise(resolve => setTimeout(resolve, 20));
  assert.equal(provider(), 'b');
  active = true;
  assert.equal((await originalRule()).phase, 'queued');
  active = false;
  complete('thread/status/changed');
  complete();
  await waitFor(() => provider() === 'a');
  active = true;
  assert.equal((await pin()).phase, 'queued');
  active = false;
  failResume = true;
  complete();
  await waitFor(async () => (await current()).phase === 'retry');
  assert.equal(provider(), 'a');
  failResume = false;
  assert.equal((await pin()).current, 'b');
  active = true;
  await originalRule();
  active = false;
  retired = true;
  complete();
  await new Promise(resolve => setTimeout(resolve, 20));
  retired = false;
  assert.equal(provider(), 'b', 'a retired connection cannot resume the thread');
  active = true;
  await originalRule();
  active = false;
  await waitFor(() => provider() === 'a');
  assert.deepEqual(sent(), noReplay);
  await control({ op: 'restoreAll' });
  await queue(user);
  console.log('PASS progress snapshot, deferred cancellation, coalesced events, offline fallback, failed rebind, retry, retired connection and no replay');
  const parentId = randomUUID();
  const parent = { ...thread, id: parentId, modelProvider: 'a', status: { type: 'active' } };
  parents.set(parentId, parent);
  const put = (threadId, provider) => control({ op: 'route', threadId, mode: 'fixed', provider });
  const fork = { threadId: parentId, threadSource: 'user', attachToSource: true, model: 'keep-me', config: { other: 42 } };
  await put(parentId, 'b');
  for (const override of [{ attachToSource: false }, { ephemeral: true }, { threadSource: 'automation' }]) {
    const p = { ...fork, ...override };
    assert.deepEqual(await internal('thread/fork', p), p);
  }
  await assert.rejects(internal('thread/fork', { ...fork, path: rollout + '.other' }), /路径/);
  const wrappedFork = await internal('thread/fork', { request: fork, replayPendingItems: true });
  assert.deepEqual(wrappedFork, { request: { ...fork, modelProvider: 'b',
    config: { other: 42, thread_unload_delay_secs: 0 } }, replayPendingItems: true });
  assert.equal(parent.modelProvider, 'a');
  assert.equal((await current()).route, null);
  thread.attachedToThreadId = parentId;
  thread.model = 'side-model';
  const attach = owner => db.prepare('UPDATE threads SET attached_thread_parent_id=? WHERE id=?').run(owner, id);
  attach(randomUUID());
  await assert.rejects(queue(user), /关联/);
  assert.equal(provider(), 'a');
  attach(parentId);
  const startCounts = sent();
  for (const owner of [id, randomUUID()]) {
    thread.attachedToThreadId = owner;
    await assert.rejects(queue(user), /关联/);
  }
  thread.attachedToThreadId = parentId;
  parent.attachedToThreadId = id;
  await assert.rejects(queue(user), /关联/);
  delete parent.attachedToThreadId;
  for (const flag of ['archived', 'ephemeral', 'agentRole']) {
    parent[flag] = true;
    await assert.rejects(queue(user), /关联/);
    delete parent[flag];
  }
  host.sharedThreadIds.add(parentId);
  await assert.rejects(queue(user), /关联/);
  host.sharedThreadIds.clear();
  list.data.pop();
  await assert.rejects(queue(user), /不可用/);
  list.data.push(b);
  failResume = true;
  await assert.rejects(queue(user), /已保留原绑定/);
  failResume = false;
  assert.equal(provider(), 'a');
  assert.deepEqual(sent(), startCounts);
  for (const method of ['thread/queue/add', 'thread/queue/start', 'turn/addUserMessage', 'turn/start']) {
    const target = provider() === 'a' ? 'b' : 'a';
    await Promise.all([put(parentId, target), internal(method, user.params)]);
    assert.equal(provider(), target);
    assert.equal(lastResume.model, 'side-model');
  }
  await put(parentId, 'b');
  const supplied = await internal('thread/resume', { threadId: id, model: 'explicit' });
  assert.equal(supplied.model, 'explicit');
  assert.equal(provider(), 'b');
  assert.equal((await current()).parentProvider, 'b');
  let reads = 0;
  onParent = () => {
    if (++reads === 1) {
      const policies = new DatabaseSync(path.join(home, 'cwfp-provider-routing-v1.sqlite'));
      policies.prepare("UPDATE routes SET provider='a' WHERE id=?").run(parentId);
      policies.close();
      parent.modelProvider = 'b';
    } else {
      const policies = new DatabaseSync(path.join(home, 'cwfp-provider-routing-v1.sqlite'));
      policies.prepare("UPDATE routes SET provider='b' WHERE id=?").run(parentId);
      policies.close();
    }
  };
  const beforeChange = sent();
  await assert.rejects(internal('turn/start', user.params), /策略在切换期间改变/);
  assert.deepEqual(sent(), beforeChange);
  onParent = undefined;
  assert.equal(db.prepare('SELECT attached_thread_parent_id AS owner FROM threads').get().owner, parentId);
  console.log('PASS attached queues, wrapped fork, parent drift, cycles, missing owner, busy parent, rollback and model preservation');
  db.close();
  console.log('PASS live defaults in both modes, per-thread targets, disambiguation and legacy policy import');
}
async function main() {
  assert(process.argv[2], 'Provide a scratch directory');
  for (const p of profiles) assert.throws(() => transform(p, Buffer.from('unknown build')), /Unsupported/);
  const home = fs.mkdtempSync(path.join(path.resolve(process.argv[2]), 'router-fixture-'));
  const fixture = process.argv[3] ? desktopSerializer(path.resolve(process.argv[3])) : {};
  await exercise(home, fixture);
  if (fixture.serialize) console.log('PASS Desktop RPC serialization for read, follow, pin, reopen, original and restore');
}
module.exports = { installFixture, desktopSerializer, assertWireData };
if (require.main === module) main().catch(error => { console.error(error); process.exitCode = 1; });
