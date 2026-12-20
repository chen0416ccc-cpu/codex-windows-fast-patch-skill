'use strict';

// This factory is also embedded in the Windows app-server host. Keep every
// dependency inside it. A connection owns its queue, RPC ids and reply map.
function createProviderRouter(host) {
  const fs = require('node:fs');
  const path = require('node:path');
  const { randomUUID } = require('node:crypto');
  const pending = new Map();
  const locks = new Set();
  const assignments = new Map();
  const threadId = value => typeof value === 'string' &&
    /^[0-9a-f]{8}(?:-[0-9a-f]{4}){3}-[0-9a-f]{12}$/i.test(value);
  const valid = value => typeof value === 'string' && /^[a-zA-Z0-9_.-]{1,200}$/.test(value);
  const check = (ok, message) => { if (!ok) throw Error(message); };
  const local = () => host.hostId === 'local' && host.isLocal &&
    host.initializedPlatformFamily === 'windows' && path.isAbsolute(host.initializedCodexHome || '');
  const storeFile = () => path.join(host.initializedCodexHome, 'cwfp-provider-routing-v1.sqlite');
  const empty = () => ({ follow: false, route: null, exceptionCount: 0 });
  function database(file, fn, create = false, readOnly = false) {
    const { DatabaseSync } = require('node:sqlite');
    if (!create) check(fs.statSync(file).isFile(), '会话数据库不存在。');
    const db = new DatabaseSync(file, { readOnly });
    try {
      db.exec('PRAGMA busy_timeout=2000');
      if (readOnly) return fn(db);
      db.exec('BEGIN IMMEDIATE');
      const result = fn(db);
      db.exec('COMMIT');
      return result;
    } finally {
      // Closing an uncommitted transaction rolls it back.
      db.close();
    }
  }
  function state(id, edit, summary = false) {
    const file = storeFile();
    if (!edit && !fs.existsSync(file)) return empty();
    return database(file, db => {
      if (edit) {
        db.exec('CREATE TABLE IF NOT EXISTS policy(singleton INTEGER PRIMARY KEY CHECK(singleton=1),follow INTEGER,allow_pins INTEGER);' +
          'INSERT OR IGNORE INTO policy VALUES(1,0,1);' +
          'CREATE TABLE IF NOT EXISTS routes(id TEXT PRIMARY KEY,original TEXT NOT NULL,mode TEXT NOT NULL,provider TEXT)');
        // A v1 user could pause all fixed routes. Never silently reactivate them.
        // Keep the saved originals, and let future choices work unconditionally.
        if (db.prepare('SELECT allow_pins FROM policy WHERE singleton=1').get().allow_pins === 0) {
          db.exec("UPDATE routes SET mode='inherit' WHERE mode='fixed'; UPDATE policy SET allow_pins=1 WHERE singleton=1");
        }
        edit(db);
      }
      const p = db.prepare('SELECT follow,allow_pins FROM policy WHERE singleton=1').get();
      const row = id ? db.prepare('SELECT original,mode,provider FROM routes WHERE id=?').get(id) : null;
      // node:sqlite returns rows with no prototype. Desktop RPC rejects such
      // values, even when nested inside an otherwise ordinary response.
      const route = row ? { original: row.original, mode: row.mode, provider: row.provider } : null;
      check(p && [0, 1].includes(p.follow) && [0, 1].includes(p.allow_pins) &&
        (!route || (valid(route.original) && ['inherit', 'fixed', 'original'].includes(route.mode) &&
          (route.mode !== 'fixed' || valid(route.provider)))), '策略记录异常，已停止切换。');
      if (!p.allow_pins && route?.mode === 'fixed') { route.mode = 'inherit'; route.provider = null; }
      const exceptionCount = summary ? db.prepare("SELECT count(*) AS n FROM routes WHERE mode='original' OR (mode='fixed' AND ?=1)").get(p.allow_pins).n : undefined;
      return { follow: !!p.follow, route, exceptionCount };
    }, !!edit, !edit);
  }
  function context() {
    const lifetime = host.captureRequestLifetime();
    const home = host.initializedCodexHome;
    const guard = () => {
      lifetime();
      check(local() && host.initializedCodexHome === home, '会话连接已改变，请重试。');
    };
    async function rpc(method, params = {}) {
      guard();
      const reply = await host.sendInternalRequest({ id: 'cwfp:' + randomUUID(), method, params }, { timeoutMs: 15000, cwfpRoutingInternal: true });
      guard();
      if (reply.error) throw Error(reply.error.message || method + ' failed');
      return reply.result;
    }
    return { rpc, guard };
  }
  function available(list, id) {
    check(valid(id) && list.data.some(p => p.id === id), '目标提供商已不可用，请重新选择。未转发本次请求。');
    return id;
  }
  function allowed(list) {
    check(list.canChangeDefault === true, '模型提供商受管理，无法修改会话绑定。');
  }
  async function inspect(ctx, id) {
    const { thread } = await ctx.rpc('thread/read', { threadId: id, includeTurns: false });
    check(thread?.id === id && valid(thread.modelProvider), '无法核实原会话绑定。');
    return thread;
  }
  function ordinary(thread) {
    return !thread.ephemeral && !thread.parentThreadId && !thread.attachedToThreadId &&
      !thread.agentNickname && !thread.agentRole && (thread.threadSource == null || thread.threadSource === 'user');
  }
  const normalize = v => path.resolve(v.replace(/^\\\\\?\\/, '')).toLowerCase();
  const excluded = id => host.isEphemeralThreadId(id) || host.subagentThreadIds?.has(id) ||
    host.sharedThreadIds?.has(id);
  function eligible(thread) {
    return !excluded(thread.id) && ordinary(thread) && ['vscode', 'cli', 'appServer'].includes(thread.source) && !thread.archived;
  }
  function select(policy, list, current) {
    const r = policy.route;
    if (r?.mode === 'original') return r.original;
    if (r?.mode === 'fixed') return r.provider;
    return policy.follow ? list.defaultProviderId : r?.original || current;
  }
  async function control(ctx, cmd) {
    const id = cmd.threadId;
    check(['get', 'policy', 'route', 'restoreAll', 'default'].includes(cmd.op) &&
      (id == null || threadId(id)) && (!id || ['get', 'route'].includes(cmd.op)), '不支持的策略请求。');
    let list = await ctx.rpc('modelProvider/list');
    let policy = state(id);
    if (cmd.op !== 'get') allowed(list);
    let thread;
    if (id) {
      thread = await inspect(ctx, id);
      check(eligible(thread), '仅支持本地普通会话。');
    }
    if (cmd.op === 'policy') {
      check(typeof cmd.follow === 'boolean', '统一设置无效。');
      policy = state(null, db => db.prepare('UPDATE policy SET follow=? WHERE singleton=1').run(+cmd.follow));
    } else if (cmd.op === 'restoreAll') {
      policy = state(null, db => db.exec("UPDATE policy SET follow=0; UPDATE routes SET mode='inherit',provider=NULL"));
    } else if (cmd.op === 'default') {
      const providerId = available(list, cmd.provider);
      const result = await ctx.rpc('modelProvider/default/set', { providerId });
      list = await ctx.rpc('modelProvider/list');
      check(result?.status === 'ok' && list.defaultProviderId === providerId,
        '默认提供商未生效，请检查设置后重新加载。');
    } else if (cmd.op === 'route') {
      check(thread && ['inherit', 'fixed', 'original'].includes(cmd.mode), '会话策略无效。');
      const provider = cmd.mode === 'fixed' ? available(list, cmd.provider) : null;
      const choice = { mode: cmd.mode, provider, original: policy.route?.original || thread.modelProvider };
      const destination = available(list, select({ follow: policy.follow, route: choice }, list, thread.modelProvider));
      policy = state(id, db => db.prepare('INSERT INTO routes(id,original,mode,provider) VALUES(?,?,?,?) ' +
        'ON CONFLICT(id) DO UPDATE SET mode=excluded.mode,provider=excluded.provider')
        .run(id, thread.modelProvider, cmd.mode, provider));
      // Explicitly rebind a failed chat when safe. Never send or replay a user
      // message from a menu action. Other conversations keep lazy activation.
      if (thread.status?.type === 'systemError' && destination !== thread.modelProvider) {
        await switchThread(ctx, thread, destination, {});
        thread = await inspect(ctx, id);
        policy = state(id);
        list = await ctx.rpc('modelProvider/list');
        allowed(list);
        check(thread.modelProvider === destination && select(policy, list, destination) === destination,
          '切换后的绑定与选择不符，请重新打开会话菜单核对。');
      }
    }
    if (!id) policy = state(null, undefined, true);
    // Expose only a hostname and optional port. Paths and query strings may contain private data.
    const summary = ({ id, name, baseUrl }) => {
      let host = '';
      try {
        if (baseUrl) {
          const url = new URL(baseUrl);
          if (/^https?:$/.test(url.protocol)) host = url.host;
        }
      } catch {}
      return { id, name: name || id, host };
    };
    return { ...policy, current: thread?.modelProvider, active: thread?.status?.type === 'active',
      failed: thread?.status?.type === 'systemError',
      effectiveId: thread ? select(policy, list, thread.modelProvider) : undefined,
      defaultId: list.defaultProviderId, managed: list.canChangeDefault !== true,
      providers: list.data.filter(p => valid(p.id)).map(summary) };
  }
  async function loaded(ctx, id) {
    let cursor = null;
    const visited = new Set();
    do {
      check(!visited.has(cursor), '会话加载列表分页异常。');
      visited.add(cursor);
      const page = await ctx.rpc('thread/loaded/list', { cursor });
      if (page.data.includes(id)) return true;
      cursor = page.nextCursor;
    } while (cursor);
    return false;
  }
  // systemError is a sticky thread state. Only its latest *terminal* turn
  // proves inactivity. Query metadata alone; never materialize conversation text.
  const running = '会话正在运行，完成后再试。';
  const uncertain = '无法确认上一轮任务已结束，未切换提供商。请刷新会话后重试。';
  function checkInactive(thread) {
    const status = thread.status;
    check(status?.type !== 'active' && !thread.activeTurnId && !thread.currentTurnId &&
      !(Array.isArray(status?.activeFlags) && status.activeFlags.length), running);
    check(status?.activeFlags == null || Array.isArray(status.activeFlags), uncertain);
  }
  async function switchable(ctx, thread, cold, previousTurn) {
    checkInactive(thread);
    const type = thread.status?.type;
    if (!previousTurn && (type === 'idle' || (cold && type === 'notLoaded'))) return null;
    check(type === 'systemError' || (previousTurn && type === 'idle'), uncertain);
    let page;
    try {
      page = await ctx.rpc('thread/turns/list', {
        threadId: thread.id, sortDirection: 'desc', limit: 1, itemsView: 'notLoaded'
      });
    } catch { throw Error(uncertain); }
    const last = Array.isArray(page?.data) && page.data.length === 1 && page.data[0];
    check(last?.status !== 'inProgress', running);
    check(typeof last?.id === 'string' && last.id && ['failed', 'interrupted', 'completed'].includes(last.status) &&
      (!previousTurn || last.id === previousTurn), uncertain);
    const now = await inspect(ctx, thread.id);
    checkInactive(now);
    check(eligible(now) && now.modelProvider === thread.modelProvider && now.path === thread.path &&
      ['systemError', 'idle'].includes(now.status?.type), uncertain);
    return last.id;
  }
  async function unload(ctx, thread, detached, previousTurn, expected) {
    const id = thread.id;
    if (!await loaded(ctx, id)) return false;
    const t = await inspect(ctx, id);
    check(eligible(t) && t.path === thread.path && t.modelProvider === expected, '会话路径或绑定已改变，请重新打开。');
    await switchable(ctx, t, false, previousTurn);
    ctx.guard();
    const result = await ctx.rpc('thread/unsubscribe', { threadId: id });
    check(result?.status === 'unsubscribed', '未能安全卸载会话，请稍后再试。');
    detached?.();
    for (let i = 0; i < 65; i++) {
      if (!await loaded(ctx, id)) return true;
      await new Promise(resolve => setTimeout(resolve, 100));
    }
    throw Error('会话仍在其他窗口使用，绑定未变。请稍后再试。');
  }
  function update(file, thread, from, to) {
    database(file, db => {
      const row = db.prepare('SELECT rollout_path FROM threads WHERE id=? AND archived=0 AND model_provider=?').get(thread.id, from);
      check(row && thread.path && normalize(row.rollout_path) === normalize(thread.path), '会话路径或绑定已改变，请重新打开。');
      const changed = db.prepare('UPDATE threads SET model_provider=? WHERE id=? AND model_provider=? AND archived=0')
        .run(to, thread.id, from);
      check(changed.changes === 1, '绑定已改变，已停止。');
    });
  }
  const fastUnload = params => ({ ...params, config: { ...params.config, thread_unload_delay_secs: 0 } });
  async function switchThread(ctx, thread, target, params) {
    const id = thread.id;
    const old = thread.modelProvider;
    const lastTurn = await switchable(ctx, thread, true);
    const saved = await host.getUserSavedConfiguration();
    ctx.guard();
    const root = saved.sqlite_home || process.env.CODEX_SQLITE_HOME || host.initializedCodexHome;
    check(path.isAbsolute(root), '无法确定 Codex 数据库目录。');
    const file = path.join(root, 'state_5.sqlite');
    const resume = async provider => {
      const result = await ctx.rpc('thread/resume', fastUnload({ ...params, threadId: id,
        modelProvider: provider, excludeTurns: true }));
      check(result.thread?.id === id && result.thread.modelProvider === provider, '重新加载后绑定不符。');
    };
    state(id, db => db.prepare("INSERT OR IGNORE INTO routes(id,original,mode) VALUES(?,?,'inherit')").run(id, old));
    let detached = false, changed = false;
    try {
      await unload(ctx, thread, () => { detached = true; }, lastTurn, old);
      if (lastTurn) check(!await loaded(ctx, id), '会话已被其他窗口重新加载，请稍后重试。');
      ctx.guard();
      update(file, thread, old, target);
      changed = true;
      await resume(target);
    } catch (error) {
      try {
        ctx.guard();
        if (changed) {
          await unload(ctx, thread, undefined, null, target);
          update(file, thread, target, old);
        }
        if (detached) await resume(old);
      } catch {
        throw Error('未转发请求，自动恢复未完成。请重新打开会话并检查原绑定 ' + old + '。');
      }
      // Do not put upstream error bodies, paths or URLs into Desktop notifications.
      const localReasons = [running, uncertain, '会话路径或绑定已改变，请重新打开。',
        '会话仍在其他窗口使用，绑定未变。请稍后再试。', '会话已被其他窗口重新加载，请稍后重试。',
        '未能安全卸载会话，请稍后再试。', '绑定已改变，已停止。'];
      if (localReasons.includes(error?.message)) throw error;
      throw Error('未转发请求，已保留原绑定 ' + old + '。请重新打开菜单核对后重试。');
    }
  }
  async function route(request, id, policy) {
    const ctx = context();
    const { method, params } = request;
    const thread = await inspect(ctx, id);
    if (!eligible(thread)) return request;
    // An explicit path takes precedence over the id for a cold resume.
    if (method === 'thread/resume' && params.path) {
      check(thread.path && path.isAbsolute(params.path) && normalize(thread.path) === normalize(params.path),
        '会话路径与 ID 不符，请重新打开。');
    }
    const list = await ctx.rpc('modelProvider/list');
    allowed(list);
    const target = available(list, select(policy, list, thread.modelProvider));
    if (target !== thread.modelProvider) {
      await switchThread(ctx, thread, target, method === 'thread/resume' ? params : {});
    }
    const latest = state(id);
    const actual = await ctx.rpc('modelProvider/list');
    allowed(actual);
    check(available(actual, select(latest, actual, target)) === target, '策略在切换期间改变，未转发本次请求，请重试。');
    if (latest.route?.mode === 'inherit' && !latest.follow && latest.route.original === target) {
      state(id, db => db.prepare("DELETE FROM routes WHERE id=? AND mode='inherit' AND original=?").run(id, target));
    }
    if (method === 'thread/resume') return { ...request, params: fastUnload({ ...params, modelProvider: target }) };
    return request;
  }
  function interested(request) {
    return ['thread/start', 'thread/resume', 'turn/start', 'turn/addUserMessage', 'thread/queue/add', 'thread/queue/start'].includes(request.method) ||
      (request.method === 'modelProvider/list' && !!request.params?.__cwfpRouting);
  }
  async function prepare(request) {
    const { method, params = {} } = request;
    const cmd = method === 'modelProvider/list' && params?.__cwfpRouting;
    if (!local()) {
      check(!cmd, '仅支持本地 Windows 会话。');
      return request;
    }
    if (cmd) {
      const editing = cmd.op === 'route' && threadId(cmd.threadId);
      if (editing) check(!locks.has(cmd.threadId) && !assignments.has(cmd.threadId), '会话正在切换，请稍后再试。');
      if (cmd.op === 'get' && assignments.has(cmd.threadId)) {
        await assignments.get(cmd.threadId).catch(() => {});
      }
      const operation = control(context(), cmd);
      if (editing) assignments.set(cmd.threadId, operation);
      let result;
      try { result = await operation; }
      finally { if (editing) assignments.delete(cmd.threadId); }
      const key = String(request.id);
      const timer = setTimeout(() => pending.delete(key), 30000);
      timer.unref?.();
      pending.set(key, { result, timer });
      return { ...request, params: {} };
    }
    if (!interested(request) || !params || params.ephemeral || params.history != null ||
        /^automation(?:_|$)/.test(params.responsesapiClientMetadata?.source || '') ||
        /^automation_/.test(params.turnTrigger || '')) return request;
    // Desktop extension calls wrap start and resume requests. Preserve the
    // transport's outer options, including replayPendingItems.
    if ((method === 'thread/start' || method === 'thread/resume') && params.request != null) {
      check(typeof params.request === 'object' && !params.request.request, '会话请求结构异常。');
      const inner = await prepare({ ...request, params: params.request });
      return { ...request, params: { ...params, request: inner.params } };
    }
    const id = params.threadId;
    if (method === 'thread/start') {
      if (!ordinary(params)) return request;
      if (!state(null).follow) return { ...request, params: fastUnload(params) };
      const list = await context().rpc('modelProvider/list');
      allowed(list);
      return { ...request, params: fastUnload({ ...params, modelProvider: available(list, list.defaultProviderId) }) };
    }
    if (!threadId(id) || excluded(id)) return request;
    // A retry immediately following a menu click waits for that exact
    // operation. If it failed, never forward the retry to the old provider.
    if (assignments.has(id)) await assignments.get(id);
    const policy = state(id);
    if (!policy.follow && !policy.route) {
      if (method !== 'thread/resume' || !ordinary(params)) return request;
      // A non-user resume must retain the native unload delay.
      const thread = await inspect(context(), id).catch(() => null);
      return thread && eligible(thread) ? { ...request, params: fastUnload(params) } : request;
    }
    check(!locks.has(id), '会话正在切换，请稍后再试。');
    locks.add(id);
    try {
      return await route(request, id, policy);
    } finally {
      locks.delete(id);
    }
  }
  function decorate(response) {
    const key = String(response.id);
    const item = pending.get(key);
    if (!item) return response;
    pending.delete(key);
    clearTimeout(item.timer);
    return response.error ? response : { ...response, result: { ...response.result, __cwfpRouting: item.result } };
  }
  return { interested, prepare, decorate };
}

module.exports = { createProviderRouter };
