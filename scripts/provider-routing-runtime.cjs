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
        (!route || (valid(route.original) && ['inherit', 'default', 'fixed', 'original'].includes(route.mode) &&
          (route.mode !== 'fixed' || valid(route.provider)))), '策略记录异常，已停止切换。');
      if (!p.allow_pins && route?.mode === 'fixed') { route.mode = 'inherit'; route.provider = null; }
      const exceptionCount = summary ? db.prepare("SELECT count(*) AS n FROM routes WHERE mode IN ('original','default') OR (mode='fixed' AND ?=1)").get(p.allow_pins).n : undefined;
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
  const normalize = v => path.resolve(v.replace(/^\\\\\?\\/, '')).toLowerCase();
  const excluded = id => host.isEphemeralThreadId(id) || host.subagentThreadIds?.has(id) ||
    host.sharedThreadIds?.has(id);
  const created = t => t.threadSource === 'agent_created_thread';
  const automated = value => typeof value === 'string' && /^automation(?:_|$)/.test(value);
  // threadSource is an analytics tag. parentThreadId is spawn lineage,
  // attachedToThreadId is ownership, and forkedFromId alone is neither.
  const childError = '子代理会话不支持切换提供商。';
  const savedError = '会话尚未保存，请保存后再试。';
  const indexError = '无法核实会话索引，请重新打开会话。';
  function restriction(t) {
    if (t.archived) return '归档会话请先取消归档。';
    if (t.ephemeral || host.isEphemeralThreadId(t.id)) return '临时会话不支持切换提供商。';
    if (host.sharedThreadIds?.has(t.id)) return '共享会话不支持切换提供商。';
    if (host.subagentThreadIds?.has(t.id) || t.parentThreadId != null || t.agentNickname || t.agentRole ||
        t.agentPath != null || t.threadSource === 'subagent' || t.source?.subAgent != null) return childError;
    if (automated(t.threadSource)) return '自动化任务不支持切换提供商。';
    if (!['vscode', 'cli', 'appServer'].includes(t.source)) return '此来源的会话不支持切换提供商。';
    if (t.attachedToThreadId != null && (!threadId(t.attachedToThreadId) || t.threadSource !== 'user')) return ownerError;
    if (created(t)) {
      if (t.ephemeral !== false || typeof t.path !== 'string' || !path.isAbsolute(t.path)) return savedError;
    } else if (t.threadSource != null && t.threadSource !== 'user') return '此类会话不支持切换提供商。';
    return null;
  }
  // An independent start has no index entry yet. Give it the same
  // idle unload behavior, but defer provider decisions to persisted reads.
  function ordinary(params, allowCreated = false) {
    return !params.ephemeral && params.parentThreadId == null && params.attachedToThreadId == null &&
      !params.agentNickname && !params.agentRole && params.agentPath == null &&
      (params.threadSource == null || params.threadSource === 'user' || (allowCreated && created(params)));
  }
  async function indexFile(ctx) {
    const saved = await host.getUserSavedConfiguration();
    ctx.guard();
    const root = saved.sqlite_home || process.env.CODEX_SQLITE_HOME || host.initializedCodexHome;
    check(path.isAbsolute(root), '无法确定 Codex 数据库目录。');
    return path.join(root, 'state_5.sqlite');
  }
  // Check only the new case. Recheck inside the write transaction before
  // rebinding. Never infer eligibility from a title, a provider or a fork.
  function createdRestriction(db, t) {
    const row = db.prepare('SELECT rollout_path,archived,source,thread_source,attached_thread_parent_id,' +
      'agent_nickname,agent_role,agent_path,EXISTS(SELECT 1 FROM thread_spawn_edges WHERE child_thread_id=threads.id) AS spawned ' +
      'FROM threads WHERE id=?').get(t.id);
    if (!row) return savedError;
    if (row.archived) return '归档会话请先取消归档。';
    if (row.spawned || row.agent_nickname || row.agent_role || row.agent_path != null) return childError;
    if (row.attached_thread_parent_id != null) return ownerError;
    check(row.archived === 0 && row.thread_source === t.threadSource && row.source === t.source &&
      row.rollout_path && normalize(row.rollout_path) === normalize(t.path), indexError);
    return null;
  }
  async function inspect(ctx, id) {
    const { thread } = await ctx.rpc('thread/read', { threadId: id, includeTurns: false });
    check(thread?.id === id && valid(thread.modelProvider), '无法核实原会话绑定。');
    let reason = restriction(thread);
    if (!reason && created(thread)) {
      const file = await indexFile(ctx);
      try { reason = database(file, db => createdRestriction(db, thread), false, true); }
      catch { throw Error(indexError); }
    }
    return { ...thread, routingRestriction: reason };
  }
  function eligible(thread) {
    return thread.routingRestriction === null && !excluded(thread.id);
  }
  const sameOwner = (a, b) => (a.attachedToThreadId ?? null) === (b.attachedToThreadId ?? null) &&
    created(a) === created(b);
  function select(policy, list, current, parentProvider) {
    const r = policy.route;
    if (r?.mode === 'default') {
      check(parentProvider != null, '仅侧边聊天支持独立跟随默认提供商。');
      return list.defaultProviderId;
    }
    if (r?.mode === 'original') return r.original;
    if (r?.mode === 'fixed') return r.provider;
    return parentProvider ?? (policy.follow ? list.defaultProviderId : r?.original || current);
  }
  // Only persisted attachments inherit. forkedFromId is lineage, not ownership.
  // Resolve the parent's pending selection without waking or rebinding it.
  const ownerError = '无法核实侧边聊天与主会话的关联，未转发请求。请重新打开会话。';
  const changedRule = '策略在切换期间改变，未转发本次请求，请重试。';
  async function resolve(ctx, thread, policy, list, seen = new Set()) {
    const owner = thread.attachedToThreadId;
    let parentProvider;
    if (owner != null) {
      seen.add(thread.id);
      check(threadId(owner) && !seen.has(owner) && seen.size <= 8 && !excluded(owner), ownerError);
      // Avoid cyclic waits when two menus are open. A turn waits for an
      // in-flight parent selection before starting its first lookup.
      check(!assignments.has(owner) && !locks.has(owner), '主会话正在切换，请稍后再试。');
      const parent = await inspect(ctx, owner).catch(() => null);
      check(parent && eligible(parent), ownerError);
      parentProvider = (await resolve(ctx, parent, state(owner), list, seen)).effectiveId;
      check(!assignments.has(owner) && !locks.has(owner), changedRule);
    }
    return { parentProvider, effectiveId: select(policy, list, thread.modelProvider, parentProvider) };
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
      check(eligible(thread), thread.routingRestriction || '会话状态已变化，请重试。');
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
      check(thread && (['inherit', 'fixed', 'original'].includes(cmd.mode) ||
        (cmd.mode === 'default' && thread.attachedToThreadId)), '会话策略无效。');
      const provider = cmd.mode === 'fixed' ? available(list, cmd.provider) : null;
      const choice = { mode: cmd.mode, provider, original: policy.route?.original || thread.modelProvider };
      const destination = available(list, (await resolve(ctx, thread, { ...policy, route: choice }, list)).effectiveId);
      policy = state(id, db => db.prepare('INSERT INTO routes(id,original,mode,provider) VALUES(?,?,?,?) ' +
        'ON CONFLICT(id) DO UPDATE SET mode=excluded.mode,provider=excluded.provider')
        .run(id, thread.modelProvider, cmd.mode, provider));
      // Explicitly rebind a failed chat when safe. Never send or replay a user
      // message from a menu action. Other conversations keep lazy activation.
      if (thread.status?.type === 'systemError' && destination !== thread.modelProvider) {
        await switchThread(ctx, thread, destination, {});
        const refreshed = await inspect(ctx, id);
        check(eligible(refreshed) && sameOwner(thread, refreshed), ownerError);
        thread = refreshed;
        policy = state(id);
        list = await ctx.rpc('modelProvider/list');
        allowed(list);
        check(thread.modelProvider === destination && (await resolve(ctx, thread, policy, list)).effectiveId === destination,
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
      ...(thread ? await resolve(ctx, thread, policy, list) : {}),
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
    check(eligible(now) && sameOwner(thread, now) && now.modelProvider === thread.modelProvider && now.path === thread.path &&
      ['systemError', 'idle'].includes(now.status?.type), uncertain);
    return last.id;
  }
  async function unload(ctx, thread, detached, previousTurn, expected) {
    const id = thread.id;
    if (!await loaded(ctx, id)) return false;
    const t = await inspect(ctx, id);
    check(eligible(t) && sameOwner(thread, t) && t.path === thread.path && t.modelProvider === expected, '会话路径或绑定已改变，请重新打开。');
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
      if (created(thread)) {
        const reason = createdRestriction(db, thread);
        check(!reason, reason);
      }
      const row = db.prepare('SELECT rollout_path,attached_thread_parent_id FROM threads WHERE id=? AND archived=0 AND model_provider=?').get(thread.id, from);
      check(!row || row.attached_thread_parent_id === (thread.attachedToThreadId ?? null), ownerError);
      check(row && thread.path && normalize(row.rollout_path) === normalize(thread.path), '会话路径或绑定已改变，请重新打开。');
      const changed = db.prepare('UPDATE threads SET model_provider=? WHERE id=? AND model_provider=? AND archived=0')
        .run(to, thread.id, from);
      check(changed.changes === 1, '绑定已改变，已停止。');
    });
  }
  const fastUnload = params => ({ ...params, config: { ...params.config, thread_unload_delay_secs: 0 } });
  // Cold resume defaults to the global model even if the provider is
  // unchanged. Preserve a saved side-chat model unless the caller chose one.
  function resumeOptions(thread, params, modelProvider) {
    const preserve = thread.attachedToThreadId && thread.model && params.model == null && params.config?.model == null;
    return fastUnload({ ...params, ...(preserve ? { model: thread.model } : {}), modelProvider });
  }
  async function switchThread(ctx, thread, target, params) {
    const id = thread.id;
    const old = thread.modelProvider;
    const lastTurn = await switchable(ctx, thread, true);
    const file = await indexFile(ctx);
    const resume = async provider => {
      const result = await ctx.rpc('thread/resume', resumeOptions(thread, { ...params, threadId: id, excludeTurns: true }, provider));
      check(result.thread?.id === id && sameOwner(thread, result.thread) && result.thread.modelProvider === provider, '重新加载后绑定不符。');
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
      const localReasons = [running, uncertain, ownerError, '会话路径或绑定已改变，请重新打开。',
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
    const fork = method === 'thread/fork';
    if (!fork && !thread.attachedToThreadId && !policy.follow && !policy.route) {
      return method === 'thread/resume' && ordinary(params, created(thread)) ? { ...request, params: fastUnload(params) } : request;
    }
    // For a fork or cold resume the core gives a supplied path priority over the id.
    if ((fork || method === 'thread/resume') && params.path) {
      check(thread.path && path.isAbsolute(params.path) && normalize(thread.path) === normalize(params.path),
        '会话路径与 ID 不符，请重新打开。');
    }
    if (thread.attachedToThreadId && assignments.has(thread.attachedToThreadId)) {
      await assignments.get(thread.attachedToThreadId);
    }
    const list = await ctx.rpc('modelProvider/list');
    allowed(list);
    const target = available(list, (await resolve(ctx, thread, policy, list)).effectiveId);
    // A fork references the source. Never switch it or write a child rule here.
    if (!fork && target !== thread.modelProvider) {
      await switchThread(ctx, thread, target, method === 'thread/resume' ? params : {});
    }
    const actual = await ctx.rpc('modelProvider/list');
    allowed(actual);
    const current = thread.attachedToThreadId ? await inspect(ctx, id) : thread;
    check(eligible(current) && sameOwner(thread, current) &&
      (!thread.attachedToThreadId || fork || current.modelProvider === target), ownerError);
    const latest = state(id);
    check(available(actual, (await resolve(ctx, current, latest, actual)).effectiveId) === target, changedRule);
    if (!fork && latest.route?.mode === 'inherit' && !latest.follow && latest.route.original === target) {
      state(id, db => db.prepare("DELETE FROM routes WHERE id=? AND mode='inherit' AND original=?").run(id, target));
    }
    if (fork) return { ...request, params: fastUnload({ ...params, modelProvider: target }) };
    if (method === 'thread/resume') return { ...request, params: resumeOptions(thread, params, target) };
    return request;
  }
  function interested(request) {
    return ['thread/start', 'thread/fork', 'thread/resume', 'turn/start', 'turn/addUserMessage', 'thread/queue/add', 'thread/queue/start'].includes(request.method) ||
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
        automated(params.threadSource) || automated(params.responsesapiClientMetadata?.source) ||
        automated(params.turnTrigger)) return request;
    // Desktop extension calls can wrap start, fork and resume requests. Preserve the
    // transport's outer options, including replayPendingItems.
    if (['thread/start', 'thread/fork', 'thread/resume'].includes(method) && params.request != null) {
      check(typeof params.request === 'object' && !params.request.request, '会话请求结构异常。');
      const inner = await prepare({ ...request, params: params.request });
      return { ...request, params: { ...params, request: inner.params } };
    }
    const id = params.threadId;
    if (method === 'thread/start') {
      if (!ordinary(params, true)) return request;
      if (created(params) || !state(null).follow) return { ...request, params: fastUnload(params) };
      const list = await context().rpc('modelProvider/list');
      allowed(list);
      return { ...request, params: fastUnload({ ...params, modelProvider: available(list, list.defaultProviderId) }) };
    }
    if (method === 'thread/fork' && (params.attachToSource !== true || !ordinary(params))) return request;
    if (!threadId(id) || excluded(id)) return request;
    // A retry immediately following a menu click waits for that exact
    // operation. If it failed, never forward the retry to the old provider.
    if (assignments.has(id)) await assignments.get(id);
    const policy = state(id);
    // Even when unification is off, an existing attachment can have a
    // pinned parent and no row of its own. Inspect before deciding to skip.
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
