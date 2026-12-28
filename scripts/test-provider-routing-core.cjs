'use strict';

// Optional integration test. No real configuration, conversation or key is used.
const fs = require('node:fs');
const path = require('node:path');
const http = require('node:http');
const assert = require('node:assert/strict');
const { once } = require('node:events');
const { createInterface } = require('node:readline');
const { spawn, spawnSync } = require('node:child_process');
const { installFixture, desktopSerializer, assertWireData } = require('./test-provider-routing.cjs');

async function run(exe, scratch, option) {
  assert(exe && path.isAbsolute(exe) && scratch, 'Usage: node test-provider-routing-core.cjs <absolute codex.exe> <scratch dir>');
  const archive = path.join(path.dirname(exe), 'app.asar');
  const { serialize, modern } = fs.existsSync(archive) ? desktopSerializer(archive) : {};
  const lab = fs.mkdtempSync(path.join(path.resolve(scratch), 'provider-test-'));
  let home = path.join(lab, 'isolated');
  const cwd = path.join(lab, 'project');
  for (const dir of [home, cwd, 'tmp', 'profile', 'local', 'appdata']) fs.mkdirSync(path.resolve(lab, dir));
  const env = Object.fromEntries(Object.entries(process.env).filter(([key]) =>
    /^(path|systemroot|comspec|systemdrive|windir|pathext|programfiles(\(x86\))?|programdata|number_of_processors|processor_architecture|psmodulepath)$/i.test(key)));
  Object.assign(env, { CODEX_HOME: home, HOME: path.join(lab, 'profile'), USERPROFILE: path.join(lab, 'profile'),
    TEMP: path.join(lab, 'tmp'), TMP: path.join(lab, 'tmp'), LOCALAPPDATA: path.join(lab, 'local'), APPDATA: path.join(lab, 'appdata'),
    HTTPS_PROXY: 'http://127.0.0.1:1', HTTP_PROXY: 'http://127.0.0.1:1', NO_PROXY: 'localhost,127.0.0.1' });
  const seen = [], models = new Map(), wireModels = [];
  let rejectNext = false, holdNext, inputTokens = 2;
  const windows = new Map(), compactions = [];
  const server = http.createServer((req, res) => {
    req.resume();
    if (!/^\/[abc]\/v1\/responses$/.test(req.url)) return res.writeHead(404).end();
    seen.push(req.url[1]);
    const index = seen.length - 1, chunks = [];
    req.on('data', chunk => chunks.push(chunk));
    req.on('end', () => { wireModels[index] = JSON.parse(Buffer.concat(chunks)).model; });
    if (rejectNext) {
      rejectNext = false;
      res.writeHead(404, { 'Content-Type': 'application/json' });
      res.end(JSON.stringify({ error: { message: 'Model not available for this test provider',
        type: 'invalid_request_error', code: 'model_not_found' } }));
      return;
    }
    const id = 'resp_' + seen.length;
    const item = { id: 'msg_' + seen.length, type: 'message', role: 'assistant', status: 'completed',
      content: [{ type: 'output_text', text: 'hello', annotations: [] }] };
    const events = [{ type: 'response.created', response: { id, status: 'in_progress' } },
      { type: 'response.output_item.done', output_index: 0, item },
      { type: 'response.completed', response: { id, status: 'completed', output: [item],
        usage: { input_tokens: inputTokens, output_tokens: 1, total_tokens: inputTokens + 1 } } }];
    res.writeHead(200, { 'Content-Type': 'text/event-stream' });
    const finish = () => res.end(events.map(e => 'event: ' + e.type + '\ndata: ' + JSON.stringify(e) + '\n\n').join(''));
    if (holdNext) {
      const hold = holdNext;
      holdNext = undefined;
      hold(finish);
    } else finish();
  });
  server.listen(0, '127.0.0.1');
  await once(server, 'listening');
  const config = provider => fs.writeFileSync(path.join(home, 'config.toml'),
    'model_provider="' + provider + '"\nmodel="gpt-5.4"\ncheck_for_update_on_startup=false\n[analytics]\nenabled=false\n[feedback]\nenabled=false\n' +
    ['a', 'b', 'c'].map(id => '[model_providers.' + id + ']\nname="Same name"\nbase_url="http://127.0.0.1:' +
      server.address().port + '/' + id + '/v1"\nwire_api="responses"\nrequest_max_retries=0\nstream_max_retries=0\n').join(''));
  async function session(callback) {
    const child = spawn(exe, ['app-server', '--stdio', '--log-dir', path.join(home, 'logs')], { cwd, env, windowsHide: true });
    child.stderr.resume();
    const pending = new Map();
    let observe;
    function wait(key) {
      return new Promise((resolve, reject) => {
        const timer = setTimeout(() => reject(Error('Timed out: ' + key)), 25000);
        timer.unref();
        pending.set(key, msg => { clearTimeout(timer); pending.delete(key); resolve(msg); });
      });
    }
    const send = msg => child.stdin.write(JSON.stringify(msg) + '\n');
    createInterface({ input: child.stdout }).on('line', line => {
      const msg = JSON.parse(line);
      if (msg.method === 'thread/tokenUsage/updated') windows.set(msg.params.threadId, msg.params.tokenUsage.modelContextWindow);
      if (msg.method === 'item/completed' && msg.params.item?.type === 'contextCompaction') compactions.push(msg.params.threadId);
      if (msg.method) observe?.(msg);
      if (msg.method === 'turn/completed') pending.get('turn:' + msg.params.threadId)?.(msg.params.turn);
      if (msg.method && msg.id != null) send({ id: msg.id, error: { code: -32601, message: 'unknown' } });
      if (!msg.method) pending.get(msg.id)?.(msg);
    });
    const raw = request => { const reply = wait(request.id); send(request); return reply; };
    let seq = 0;
    const host = { hostId: 'local', isLocal: true, initializedPlatformFamily: 'windows', initializedCodexHome: home,
      registerInternalNotificationHandler: (handler, filter) => {
        observe = event => { if (filter.methods.includes(event.method)) handler(event); };
      },
      isEphemeralThreadId: () => false, captureRequestLifetime: () => () => {}, options: {
        prepareDesktopRequest: e => /^(thread|turn)\//.test(e.method) ? Promise.resolve(e) : undefined
      },
      dispatchInternalRequest: async request => host.deliverResponse(await raw(request)),
      getUserSavedConfiguration: async () => (await raw({ id: ++seq, method: 'config/read', params: { includeLayers: false } })).result.config };
    installFixture(host, modern);
    async function rpc(method, params) {
      const request = { id: ++seq, method, params };
      const response = request.id % 2 ? await host.sendInternalRequest(request) :
        await host.dispatchInternalRequest((await host.clientRequestQueue.prepareDesktopRequest(request, false)) ?? request);
      assert(!response.error, method + ' ' + JSON.stringify(response.error));
      if (params?.__cwfpRouting) {
        if (serialize) serialize(response);
        assertWireData(response.result.__cwfpRouting);
      }
      return response.result;
    }
    async function turn(threadId, target, expectFailure = false, extra = {}, requests = 1) {
      windows.delete(threadId);
      const index = seen.length;
      const done = wait('turn:' + threadId);
      done.catch(() => {});
      await rpc('turn/start', { threadId, input: [{ type: 'text', text: 'test' }], ...extra });
      const result = await done;
      assert.equal(result.status, expectFailure ? 'failed' : 'completed', JSON.stringify(result.error));
      if (expectFailure) assert.equal(result.error?.codexErrorInfo, 'modelNotFound');
      assert.deepEqual(seen.slice(index), Array(requests).fill(target));
      if (models.has(threadId)) assert.equal(wireModels[index], models.get(threadId), 'side model sent over loopback');
      console.log(expectFailure ? 'Expected modelNotFound from' : 'OK turn', target);
    }
    try {
      const info = await rpc('initialize', { clientInfo: { name: 'provider_route_probe', title: 'provider probe', version: '0.1.0' },
        capabilities: { experimentalApi: true } });
      assert.equal(info.platformFamily, 'windows');
      console.log(info.userAgent);
      send({ method: 'initialized' });
      const control = async command => (await rpc('modelProvider/list', { __cwfpRouting: command })).__cwfpRouting;
      const start = async () => (await rpc('thread/start', { cwd, threadSource: 'user', approvalPolicy: 'never', sandbox: 'read-only' })).thread.id;
      await callback({ rpc, turn, control, start });
    } finally {
      child.stdin.end();
      const timer = setTimeout(() => child.kill(), 5000);
      if (child.exitCode === null) await once(child, 'exit');
      clearTimeout(timer);
    }
  }
  try {
    config('a');
    if (option === '--limits-only') {
      const toml = path.join(home, 'config.toml');
      const original = 'model_context_window=256000\nmodel_auto_compact_token_limit=210000\n' + fs.readFileSync(toml, 'utf8');
      fs.writeFileSync(toml, original);
      let main, side, special, plain;
      await session(async ({ rpc, control, turn, start }) => {
        const list = async kind => control({ op: 'contexts', kind });
        const toggle = async enabled => control({ op: 'contextToggle', enabled, revision: (await control({ op: 'get' })).contextRevision });
        const set = async (kind, key, window, compact = null) => control({ op: 'contextSet', kind, key,
          revision: (await list(kind)).contextRevision, value: window == null ? null : { window, compact } });
        const pin = (threadId, provider) => control({ op: 'route', threadId, mode: 'fixed', provider });
        const check = async (id, provider, tokens, model) => {
          await turn(id, provider, false, model ? { model } : {});
          if (model) assert.equal(wireModels.at(-1), model);
          assert.equal(windows.get(id), tokens * 0.95);
        };
        const catalog = await list('model');
        assert(!catalog.contextEnabled);
        const ordinary = catalog.items.filter(m => !m.id.includes('review'));
        assert(ordinary.length >= 2);
        [special, plain] = ordinary.map(m => m.id);
        const fresh = () => rpc('thread/start', { cwd, threadSource: 'user', model: special, approvalPolicy: 'never', sandbox: 'read-only' })
          .then(r => r.thread.id);
        main = await fresh();
        await check(main, 'a', 256000);
        await assert.rejects(set('model', special, 96000), /启用/);
        await assert.rejects(set('provider', 'a', 64000, 64000), /无效/);
        await assert.rejects(set('provider', 'missing', 64000), /不可用/);
        await set('provider', 'a', 64000);
        await set('provider', 'b', 512000, 400000);
        await assert.rejects(control({ op: 'contextToggle', enabled: true, revision: 0 }), /变化/);
        await check(main, 'a', 64000);
        await toggle(true);
        await assert.rejects(set('model', 'not-in-model-list', 64000), /不在/);
        await set('model', special, 128000);
        await check(main, 'a', 128000);
        const other = await fresh();
        await check(other, 'a', 128000);
        const fork = async model => (await rpc('thread/fork', { threadId: main, threadSource: 'user',
          attachToSource: true, excludeTurns: true, model })).thread.id;
        side = await fork(plain);
        const independent = await fork(special);
        await pin(independent, 'c');
        await check(side, 'a', 64000);
        await pin(main, 'b');
        await check(main, 'b', 128000);
        await check(side, 'b', 512000);
        await check(independent, 'c', 128000);
        await check(main, 'b', 512000, plain);
        await rpc('thread/settings/update', { threadId: main, model: special });
        await check(main, 'b', 128000);
        await toggle(false);
        await check(main, 'b', 512000);
        await check(other, 'a', 64000);
        await check(independent, 'c', 256000);
        assert.equal((await list('model')).items.find(m => m.id === special).limit.window, 128000);
        await toggle(true);
        await check(main, 'b', 128000);
        await check(independent, 'c', 128000);
        await check(other, 'a', 128000);
        const unsaved = await fresh();
        await set('model', special, 92000);
        await check(unsaved, 'a', 128000);
        await check(unsaved, 'a', 92000);
        let release;
        const paused = new Promise(resolve => { holdNext = finish => { release = finish; resolve(); }; });
        const running = turn(unsaved, 'a');
        await Promise.race([paused, running.then(() => { throw Error('not held'); })]);
        const before = seen.length;
        try { await set('model', special, 100000); assert.equal(seen.length, before); }
        finally { release(); }
        await running;
        assert.equal(windows.get(unsaved), 87400);
        await check(unsaved, 'a', 100000);
        await set('model', special, null);
        await check(unsaved, 'a', 64000);
        await set('provider', 'a', null);
        await check(unsaved, 'a', 256000);
        await set('provider', 'a', 128000, 30000);
        await set('model', special, 128000, 96000);
        inputTokens = 45000;
        await check(unsaved, 'a', 128000, plain);
        await check(other, 'a', 128000);
        inputTokens = 2;
        await turn(unsaved, 'a', false, {}, 2);
        await turn(other, 'a');
        assert.deepEqual(compactions, [unsaved]);
        assert.equal((await control({op:'get'})).defaultId, 'a');
        console.log('PASS priority, live turns, model changes, sidebar, isolation, stale edits, reset, busy, empty thread and compaction');
      });
      await session(async ({ rpc, control, turn }) => {
        for (const [id, model, amount] of [[main, special, 128000], [side, plain, 512000]]) {
          await rpc('thread/resume', { threadId: id, model, excludeTurns: true });
          await turn(id, 'b');
          assert.equal(windows.get(id), amount * 0.95);
        }
        assert((await control({ op: 'get' })).contextEnabled);
      });
      assert.equal(fs.readFileSync(toml, 'utf8'), original);
      console.log('PASS cold resume, provider and model limits persist, global config byte-identical');
      return;
    }
    if (!option || option === '--switch-only') {
      let main, side;
      await session(async ({ rpc, control, turn, start }) => {
        const get = threadId => control({ op: 'get', threadId });
        const select = (threadId, mode, provider) => control({ op: 'route', threadId, mode, provider });
        const actual = async (threadId, expected) => {
          const { thread } = await rpc('thread/read', { threadId, includeTurns: false });
          assert.equal(thread.modelProvider, expected);
          assert.equal((await get(threadId)).current, expected);
        };
        main = await start();
        await turn(main, 'a');
        const attach = async () => (await rpc('thread/fork', { threadId: main, threadSource: 'user',
          attachToSource: true, excludeTurns: true, model: 'gpt-5.3-codex' })).thread.id;
        side = await attach();
        const pinned = await attach(), independent = await attach();
        await select(pinned, 'fixed', 'c');
        await select(independent, 'default');
        await select(main, 'fixed', 'b');
        await actual(main, 'b');
        await actual(side, 'b');
        await actual(pinned, 'c');
        await actual(independent, 'a');
        await control({ op: 'policy', follow: true });
        await control({ op: 'default', provider: 'c' });
        await actual(independent, 'c');
        await actual(main, 'b');
        await actual(side, 'b');
        const applied = await select(main, 'inherit');
        assert.equal(applied.current, 'c');
        await actual(side, 'c');
        await select(side, 'fixed', 'b');
        await actual(side, 'b');
        await select(side, 'default');
        await actual(side, 'c');
        await select(main, 'original');
        await actual(main, 'a');
        await actual(side, 'c');
        await select(side, 'inherit');
        await actual(side, 'a');
        assert.equal(seen.length, 1, 'menu operations must not send any inference');
        // Hold a real loopback response open. No synthetic "idle" or
        // completion event: the isolated app-server has to publish both.
        let release;
        const paused = new Promise(resolve => { holdNext = send => { release = send; resolve(); }; });
        const running = turn(main, 'a');
        try {
          await Promise.race([paused, running.then(() => { throw Error('turn was not held'); })]);
          const first = await select(main, 'fixed', 'b');
          assert.equal(first.phase, 'queued');
          await actual(main, 'a');
          await actual(side, 'b');
          assert.equal((await select(main, 'original')).phase, undefined, 'cancel queued change');
          await actual(side, 'a');
          assert.equal((await select(main, 'inherit')).phase, 'queued');
          await control({ op: 'default', provider: 'b' });
          assert.equal((await get(main)).effectiveId, 'b');
          await actual(main, 'a');
          await actual(side, 'b');
          await actual(independent, 'b');
          await actual(pinned, 'c');
          assert.equal(seen.length, 2);
        } finally {
          release?.();
          await running;
        }
        const deadline = Date.now() + 5500;
        let after;
        do {
          await new Promise(resolve => setTimeout(resolve, 40));
          after = await get(main);
        } while (after.current !== 'b' && Date.now() < deadline);
        assert.equal(after.current, 'b', 'completion must rebind before another turn');
        assert(!after.phase && !after.active);
        assert.equal(seen.length, 2);
        await turn(main, 'b');
        await turn(side, 'b');
        await control({ op: 'restoreAll' });
        await actual(main, 'a');
        await actual(side, 'a');
        await actual(independent, 'a');
        await actual(pinned, 'a');
      });
      await session(async ({ rpc, control, turn }) => {
        await control({ op: 'policy', follow: true });
        const cold = await control({ op: 'get', threadId: main });
        assert.equal(cold.phase, 'cold');
        assert.equal(cold.current, 'a');
        assert.equal((await rpc('thread/loaded/list', {})).data.length, 0);
        const now = await control({ op: 'route', threadId: main, mode: 'inherit' });
        assert.equal(now.current, 'b');
        assert.equal(now.phase, undefined);
        assert.equal((await control({ op: 'get', threadId: side })).current, 'a');
        assert.equal(seen.length, 4);
        await turn(main, 'b');
      });
      assert.deepEqual(seen, ['a', 'a', 'b', 'b', 'b']);
      console.log('PASS live rebind, three side modes, held turn, cancel, latest default, automatic completion, cold menu and no replay');
      if (option === '--switch-only') return;
      home = fs.mkdtempSync(path.join(lab, 'created-'));
      env.CODEX_HOME = home;
      config('a');
      seen.length = 0;
    }
    if (option !== '--recovery-only' && option !== '--side-only') {
      // A Desktop-created independent chat has an analytics tag even when
      // it has no spawn parent. Compare it with a normal chat after restart.
      const pairs = [];
      await session(async ({ rpc, turn, control }) => {
        for (const threadSource of ['user', 'agent_created_thread']) {
          const main = (await rpc('thread/start', { cwd, threadSource, approvalPolicy: 'never', sandbox: 'read-only' })).thread;
          assert.equal(main.threadSource, threadSource);
          assert.equal(main.parentThreadId, null);
          assert.equal(main.attachedToThreadId, null);
          await turn(main.id, 'a');
          if (threadSource === 'agent_created_thread') {
            // A fresh thread must be releasable on its first provider change.
            await control({ op: 'route', threadId: main.id, mode: 'fixed', provider: 'b' });
            await turn(main.id, 'b');
            await control({ op: 'route', threadId: main.id, mode: 'inherit' });
            await turn(main.id, 'a');
          }
          const side = (await rpc('thread/fork', { threadId: main.id, attachToSource: true, threadSource: 'user',
            excludeTurns: true, model: 'gpt-5.3-codex', modelProvider: 'a' })).thread;
          assert.equal(side.attachedToThreadId, main.id);
          models.set(side.id, side.model);
          pairs.push({ threadSource, main: main.id, side: side.id });
        }
        await control({ op: 'policy', follow: true });
      });
      await session(async ({ rpc, turn, control }) => {
        const get = threadId => control({ op: 'get', threadId });
        const count = seen.length;
        await control({ op: 'default', provider: 'b' });
        for (const { threadSource, main, side } of pairs) {
          const read = (await rpc('thread/read', { threadId: main, includeTurns: false })).thread;
          assert.equal(read.status.type, 'notLoaded');
          assert.equal(read.threadSource, threadSource);
          const data = await get(main);
          assert.equal(data.current, 'a');
          assert.equal(data.effectiveId, 'b');
          assert.equal((await get(side)).parentProvider, 'b');
        }
        assert.equal(seen.length, count);
        for (const { main, side } of pairs) {
          for (const threadId of [main, side]) {
            assert.equal((await rpc('thread/resume', { threadId })).thread.modelProvider, 'b');
            await turn(threadId, 'b');
          }
        }
        const { main, side } = pairs[1];
        await control({ op: 'route', threadId: main, mode: 'fixed', provider: 'c' });
        assert.equal((await get(side)).effectiveId, 'c');
        assert.equal((await get(side)).current, 'c');
        await turn(side, 'c');
        assert.equal((await get(main)).current, 'c');
        const child = (await rpc('thread/fork', { threadId: main, threadSource: 'user', attachToSource: true,
          excludeTurns: true, modelProvider: 'a' })).thread;
        assert.equal(child.modelProvider, 'c');
        await control({ op: 'route', threadId: side, mode: 'default' });
        await turn(side, 'b');
        await control({ op: 'route', threadId: side, mode: 'fixed', provider: 'a' });
        await turn(side, 'a');
        await turn(main, 'c');
        assert.equal((await get(pairs[0].main)).effectiveId, 'b');
      });
      await session(async ({ rpc, turn, control }) => {
        const { main, side } = pairs[1];
        for (const [threadId, expected] of [[side, 'a'], [main, 'c']]) {
          assert.equal((await rpc('thread/resume', { threadId })).thread.modelProvider, expected);
          await turn(threadId, expected);
        }
        await control({ op: 'restoreAll' });
        await turn(main, 'a');
        await turn(side, 'a');
        const t = (await rpc('thread/read', { threadId: main, includeTurns: false })).thread;
        assert.equal(t.threadSource, 'agent_created_thread');
        assert.equal((await control({ op: 'get', threadId: side })).parentProvider, 'a');
      });
      assert.deepEqual(seen, ['a', 'a', 'b', 'a', 'b', 'b', 'b', 'b', 'c', 'b', 'a', 'c', 'a', 'c', 'a', 'a']);
      console.log('PASS agent-created main, ordinary control, cold menu, side, pin, fork, independent default, restart and restore:', seen.join(' → '));
      if (option === '--created-only') return;
      home = fs.mkdtempSync(path.join(lab, 'side-'));
      env.CODEX_HOME = home;
      config('a');
      seen.length = 0;
    }
    if (option !== '--recovery-only') {
      let main, first, pinned, byDefault;
      await session(async ({ rpc, turn, control, start }) => {
        main = await start();
        const get = threadId => control({ op: 'get', threadId });
        const set = (threadId, provider) => control({ op: 'route', threadId, mode: provider ? 'fixed' : 'inherit', provider });
        async function fork(attachToSource, expected) {
          const model = attachToSource ? 'gpt-5.3-codex' : 'gpt-5.4';
          const reply = await rpc('thread/fork', { threadId: main, attachToSource, threadSource: 'user',
            excludeTurns: true, model, modelProvider: 'a' });
          assert.equal(reply.thread.attachedToThreadId, attachToSource ? main : null);
          assert.equal(reply.thread.forkedFromId, main);
          assert.equal(reply.thread.modelProvider, expected);
          assert.equal(reply.thread.model, model);
          if (attachToSource) models.set(reply.thread.id, model);
          return reply.thread.id;
        }
        await turn(main, 'a');
        first = await fork(true, 'a');
        await turn(first, 'a');
        await assert.rejects(control({ op: 'route', threadId: main, mode: 'default' }), /会话策略无效/);
        await set(main, 'b');
        const pending = await get(first);
        assert(!pending.follow && pending.route?.mode === 'inherit' && pending.effectiveId === 'b' && pending.parentProvider === 'b');
        assert.equal(pending.current, 'b', 'the attached chat must follow before the next send');
        await turn(first, 'b');
        pinned = await fork(true, 'b');
        assert.equal((await get(main)).current, 'b', 'source must not be rebound by child');
        await turn(pinned, 'b');
        const standalone = await fork(false, 'a');
        assert.equal((await get(standalone)).parentProvider, undefined);
        await turn(standalone, 'a');
        await turn(main, 'b');
        byDefault = await fork(true, 'b');
        const independent = await control({ op: 'route', threadId: byDefault, mode: 'default' });
        assert.equal(independent.route.provider, null);
        assert.equal(independent.parentProvider, 'b');
        assert.equal(independent.effectiveId, 'a');
        assert.equal((await control({ op: 'get' })).exceptionCount, 2);
        await turn(byDefault, 'a');
        await set(pinned, 'c');
        await turn(pinned, 'c');
        await control({ op: 'policy', follow: true });
        await control({ op: 'default', provider: 'c' });
        await turn(byDefault, 'c');
        await turn(main, 'b');
        await turn(first, 'b');
        await set(main);
        await turn(first, 'c');
        await control({ op: 'policy', follow: false });
        await turn(first, 'a');
        await turn(byDefault, 'c');
        await turn(pinned, 'c');
        rejectNext = true;
        await turn(first, 'a', true);
        const before = seen.length;
        await set(main, 'b');
        assert.equal((await get(first)).effectiveId, 'b');
        assert.equal(seen.length, before, 'no prompt replay after parent change');
        await turn(first, 'b');
        rejectNext = true;
        await turn(pinned, 'c', true);
        const count = seen.length;
        const inherited = await set(pinned);
        assert.equal(inherited.current, 'b');
        assert.equal(inherited.parentProvider, 'b');
        assert.equal(seen.length, count, 'no prompt replay after side menu selection');
        await turn(pinned, 'b');
        await set(pinned, 'a');
        await turn(pinned, 'a');
        await set(main, 'c');
        await control({ op: 'default', provider: 'b' });
        await turn(byDefault, 'b');
      });
      await session(async ({ rpc, turn, control }) => {
        for (const [threadId, expected] of [[first, 'c'], [pinned, 'a'], [byDefault, 'b']]) {
          const { thread } = await rpc('thread/resume', { threadId, modelProvider: 'b' });
          assert.equal(thread.attachedToThreadId, main);
          assert.equal(thread.modelProvider, expected);
          assert.equal(thread.model, models.get(threadId));
          await turn(threadId, expected);
        }
        await control({ op: 'route', threadId: pinned, mode: 'inherit' });
        await turn(pinned, 'c');
        await turn(main, 'c');
        await control({ op: 'default', provider: 'a' });
        await turn(byDefault, 'a');
        const saved = await control({ op: 'get', threadId: byDefault });
        assert.equal(saved.route.mode, 'default');
        assert.equal(saved.parentProvider, 'c');
        await control({ op: 'route', threadId: byDefault, mode: 'inherit' });
        await turn(byDefault, 'c');
        await control({ op: 'route', threadId: byDefault, mode: 'default' });
        await control({ op: 'restoreAll' });
        await control({ op: 'default', provider: 'b' });
        await turn(byDefault, 'a');
        assert.equal((await control({ op: 'get' })).exceptionCount, 0);
      });
      console.log('PASS independent default, parent and fixed choices, persistence and restore-all');
      console.log('PASS attached fork, ordinary fork, live source, sibling isolation, both modes, 404, no replay and restart:', seen.join(' → '));
      if (option === '--side-only') return;
      home = fs.mkdtempSync(path.join(lab, 'recovery-'));
      env.CODEX_HOME = home;
      config('a');
      seen.length = 0;
    }
    // Regression: V5 stored a valid pin, then rejected every retry because
    // thread.status stayed systemError after a terminal HTTP 404.
    let failedChat;
    await session(async ({ rpc, turn, control, start }) => {
      await control({ op: 'policy', follow: true });
      failedChat = await start();
      const id = failedChat;
      const read = () => control({ op: 'get', threadId: id });
      await turn(id, 'a');
      rejectNext = true;
      await turn(id, 'a', true);
      const failed = await read();
      assert(failed.failed && !failed.active && failed.current === 'a');
      const count = seen.length;
      const fixed = await control({ op: 'route', threadId: id, mode: 'fixed', provider: 'b' });
      assert.equal(fixed.current, 'b');
      assert.equal(fixed.effectiveId, 'b');
      assert.equal(fixed.route.original, 'a');
      assert.equal(fixed.defaultId, 'a');
      assert.equal(seen.length, count, 'selection must never replay a prompt');
      const last = await rpc('thread/turns/list', { threadId: id, itemsView: 'notLoaded', sortDirection: 'desc', limit: 1 });
      assert.equal(last.data[0].status, 'failed');
      assert.equal(last.data[0].items.length, 0);
      await turn(id, 'b');
      // A live global default change also handles a terminal failed chat.
      await control({ op: 'route', threadId: id, mode: 'inherit' });
      rejectNext = true;
      await turn(id, 'a', true);
      await control({ op: 'default', provider: 'c' });
      const pending = await read();
      assert(!pending.failed && pending.current === 'c' && pending.effectiveId === 'c');
      assert.equal(seen.length, count + 2, 'no automatic replay on a default change');
      await turn(id, 'c');
      assert.equal((await read()).current, 'c');
    });
    await session(async ({ rpc, turn }) => {
      const response = await rpc('thread/resume', { threadId: failedChat, modelProvider: 'a' });
      assert.equal(response.thread.modelProvider, 'c');
      await turn(failedChat, 'c');
    });
    assert.deepEqual(seen, ['a', 'a', 'b', 'a', 'c', 'c']);
    console.log('PASS systemError: HTTP 404, direct rebind, no replay, one retry to B, automatic rebind to C and restart');
    if (option === '--recovery-only') return;
    home = fs.mkdtempSync(path.join(lab, 'baseline-'));
    env.CODEX_HOME = home;
    config('a');
    seen.length = 0;
    let first, other;
    await session(async ({ rpc, turn, control, start }) => {
      first = await start();
      await turn(first, 'a');
      const s = await control({ op: 'get' });
      assert.equal(s.follow, false);
      assert(!fs.existsSync(path.join(home, 'cwfp-provider-routing-v1.sqlite')));
      // Changing the default does not move old conversations while unified mode is off.
      assert.equal((await control({ op: 'default', provider: 'b' })).defaultId, 'b');
      await turn(first, 'a');
      await turn(await start(), 'b');
      assert.equal((await control({ op: 'route', threadId: first, mode: 'fixed', provider: 'b' })).effectiveId, 'b');
      await turn(first, 'b');
      await control({ op: 'route', threadId: first, mode: 'inherit' });
      await turn(first, 'a');
      await control({ op: 'default', provider: 'a' });
      await control({ op: 'policy', follow: true });
      other = await start();
      await turn(other, 'a');
      assert.equal((await control({ op: 'default', provider: 'b' })).defaultId, 'b');
      await turn(first, 'b');
      const reopened = await control({ op: 'get', threadId: first });
      assert.equal(reopened.route.original, 'a');
      assert.equal(reopened.route.mode, 'inherit');
      assert.equal(reopened.effectiveId, 'b');
      assert((await rpc('thread/loaded/list', {})).data.includes(other));
      assert.equal((await control({ op: 'get', threadId: other })).current, 'b');
      await turn(await start(), 'b');
      await control({ op: 'route', threadId: other, mode: 'fixed', provider: 'a' });
      await turn(other, 'a');
      assert.equal((await control({ op: 'get', threadId: first })).route.original, 'a');
    });
    await session(async ({ rpc, control, turn }) => {
      assert.equal((await control({ op: 'get' })).defaultId, 'b');
      await control({ op: 'route', threadId: other, mode: 'inherit' });
      const response = await rpc('thread/resume', { threadId: other, modelProvider: 'a' });
      assert.equal(response.thread.id, other);
      assert.equal(response.thread.modelProvider, 'b');
      assert(response.thread.turns.length > 0);
      await turn(other, 'b');
      await control({ op: 'route', threadId: other, mode: 'original' });
      await turn(other, 'a');
      await control({ op: 'restoreAll' });
      assert.equal((await rpc('thread/resume', { threadId: first })).thread.modelProvider, 'a');
      await turn(first, 'a');
      await turn(other, 'a');
    });
    // Rebuild a fresh index from both formats before any post-sync turn.
    const sessions = path.join(home, 'sessions');
    const file = fs.readdirSync(sessions, { recursive: true }).find(f => f.endsWith(other + '.jsonl'));
    assert(file);
    const plain = path.join(sessions, file);
    const zstd = require('node:zlib');
    fs.writeFileSync(plain + '.zst', zstd.zstdCompressSync(fs.readFileSync(plain)));
    fs.unlinkSync(plain);
    config('b');
    const sync = spawnSync('powershell.exe', ['-NoProfile', '-NonInteractive', '-ExecutionPolicy', 'Bypass',
      '-File', path.join(__dirname, 'sync-codex-provider-history.ps1'), '-CodexHome', home], { env, cwd, encoding: 'utf8', windowsHide: true });
    assert.equal(sync.status, 0, sync.stdout + sync.stderr);
    home = path.join(lab, 'fresh');
    env.CODEX_HOME = home;
    fs.mkdirSync(home);
    config('b');
    fs.cpSync(sessions, path.join(home, 'sessions'), { recursive: true });
    await session(async ({ rpc, turn }) => {
      for (const id of [first, other]) {
        assert.equal((await rpc('thread/resume', { threadId: id })).thread.modelProvider, 'b');
        await turn(id, 'b');
      }
    });
    // The native three-dot menu uses config/batchWrite without reloading.
    // Capture destinations of both new and unified chats, without a restart.
    for (const target of ['c', 'b', 'a']) {
      home = fs.mkdtempSync(path.join(lab, 'manual-'));
      env.CODEX_HOME = home;
      config('a');
      await session(async ({ rpc, turn, control, start }) => {
        const existing = await start();
        await turn(existing, 'a');
        await control({ op: 'policy', follow: true });
        const result = await rpc('config/batchWrite', {
          edits: [{ keyPath: 'model_provider', value: 'b', mergeStrategy: 'replace' }],
          filePath: null, expectedVersion: null, reloadUserConfig: false
        });
        assert.equal(result.status, 'ok');
        assert.equal((await control({ op: 'get' })).defaultId, 'b');
        await assert.rejects(control({ op: 'syncDefault', provider: 'c' }), /策略在切换期间改变/);
        await control({ op: 'syncDefault', provider: 'b' });
        assert.equal((await control({ op: 'get', threadId: existing })).current, 'b');
        await turn(await start(), 'b');
        await turn(existing, 'b');
        if (target !== 'b') await control({ op: 'default', provider: target });
        assert.equal((await control({ op: 'get' })).defaultId, target);
        assert.equal((await rpc('config/read', { includeLayers: false, cwd: null })).config.model_provider, target);
        await turn(await start(), target);
        await turn(existing, target);
        console.log('PASS manual a to b then quick selection', target);
      });
    }
    if (serialize) console.log('PASS actual Desktop serializer on both client dispatch paths');
    console.log('OK isolated core, same-name providers and index rebuild:', seen.join(' → '));
  } finally {
    server.close();
    console.log('Isolated scratch:', lab);
  }
}

run(...process.argv.slice(2)).catch(error => { console.error(error); process.exitCode = 1; });
