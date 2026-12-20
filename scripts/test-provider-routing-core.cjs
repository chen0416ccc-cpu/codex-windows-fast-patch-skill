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
  const serialize = fs.existsSync(archive) ? desktopSerializer(archive) : null;
  const lab = fs.mkdtempSync(path.join(path.resolve(scratch), 'provider-test-'));
  let home = path.join(lab, 'isolated');
  const cwd = path.join(lab, 'project');
  for (const dir of [home, cwd, 'tmp', 'profile', 'local', 'appdata']) fs.mkdirSync(path.resolve(lab, dir));
  const env = Object.fromEntries(Object.entries(process.env).filter(([key]) =>
    /^(path|systemroot|comspec|systemdrive|windir|pathext|programfiles(\(x86\))?|programdata|number_of_processors|processor_architecture|psmodulepath)$/i.test(key)));
  Object.assign(env, { CODEX_HOME: home, HOME: path.join(lab, 'profile'), USERPROFILE: path.join(lab, 'profile'),
    TEMP: path.join(lab, 'tmp'), TMP: path.join(lab, 'tmp'), LOCALAPPDATA: path.join(lab, 'local'), APPDATA: path.join(lab, 'appdata'),
    HTTPS_PROXY: 'http://127.0.0.1:1', HTTP_PROXY: 'http://127.0.0.1:1', NO_PROXY: 'localhost,127.0.0.1' });
  const seen = [];
  let rejectNext = false;
  const server = http.createServer((req, res) => {
    req.resume();
    if (!/^\/[abc]\/v1\/responses$/.test(req.url)) return res.writeHead(404).end();
    seen.push(req.url[1]);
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
        usage: { input_tokens: 2, output_tokens: 1, total_tokens: 3 } } }];
    res.writeHead(200, { 'Content-Type': 'text/event-stream' });
    res.end(events.map(e => 'event: ' + e.type + '\ndata: ' + JSON.stringify(e) + '\n\n').join(''));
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
      if (msg.method === 'turn/completed') pending.get('turn:' + msg.params.threadId)?.(msg.params.turn);
      if (msg.method && msg.id != null) send({ id: msg.id, error: { code: -32601, message: 'unknown' } });
      if (!msg.method) pending.get(msg.id)?.(msg);
    });
    const raw = request => { const reply = wait(request.id); send(request); return reply; };
    let seq = 0;
    const host = { hostId: 'local', isLocal: true, initializedPlatformFamily: 'windows', initializedCodexHome: home,
      isEphemeralThreadId: () => false, captureRequestLifetime: () => () => {}, options: {
        prepareDesktopRequest: e => /^(thread|turn)\//.test(e.method) ? Promise.resolve(e) : undefined
      },
      dispatchInternalRequest: async request => host.deliverResponse(await raw(request)),
      getUserSavedConfiguration: async () => (await raw({ id: ++seq, method: 'config/read', params: { includeLayers: false } })).result.config };
    installFixture(host);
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
    async function turn(threadId, target, expectFailure = false) {
      const index = seen.length;
      const done = wait('turn:' + threadId);
      done.catch(() => {});
      await rpc('turn/start', { threadId, input: [{ type: 'text', text: 'test' }] });
      const result = await done;
      assert.equal(result.status, expectFailure ? 'failed' : 'completed', JSON.stringify(result.error));
      if (expectFailure) assert.equal(result.error?.codexErrorInfo, 'modelNotFound');
      assert.deepEqual(seen.slice(index), [target]);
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
      // Cover a saved target that differs on retry without a fresh menu click.
      await control({ op: 'route', threadId: id, mode: 'inherit' });
      rejectNext = true;
      await turn(id, 'a', true);
      await control({ op: 'default', provider: 'c' });
      const pending = await read();
      assert(pending.failed && pending.current === 'a' && pending.effectiveId === 'c');
      await turn(id, 'c');
      assert.equal((await read()).current, 'c');
    });
    await session(async ({ rpc, turn }) => {
      const response = await rpc('thread/resume', { threadId: failedChat, modelProvider: 'a' });
      assert.equal(response.thread.modelProvider, 'c');
      await turn(failedChat, 'c');
    });
    assert.deepEqual(seen, ['a', 'a', 'b', 'a', 'c', 'c']);
    console.log('PASS systemError: HTTP 404, direct rebind, no replay, one retry to B, pending retry to C and restart');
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
      assert.equal((await control({ op: 'get', threadId: other })).current, 'a');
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
