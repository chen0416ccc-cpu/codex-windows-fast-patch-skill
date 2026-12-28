'use strict';

// Embedded as a closure in the local app-server host. Rules are independent
// of provider bindings. Never use a model name as a SQL or object key.
function createContextLimits({ host, database, storeFile, state, check, available, allowed, valid }) {
  const fs = require('node:fs');
  const applied = new Map(), opening = new Map();
  const empty = () => ({ revision: 0, enabled: false, providers: new Map(), models: new Map() });
  const size = v => Number.isSafeInteger(v) && v > 1;
  const validLimit = v => v && size(v.window) && (v.compact === null ||
    (Number.isSafeInteger(v.compact) && v.compact > 0 && v.compact < v.window));
  const modelId = id => typeof id === 'string' && id.length > 0 && id.length <= 1024 && !/[\x00-\x1f\x7f]/.test(id);
  const invalid = '上下文设置无效。';
  function read(db) {
    const saved = empty();
    if (!db.prepare("SELECT 1 FROM sqlite_master WHERE type='table' AND name='context_options'").get()) return saved;
    const opt = db.prepare('SELECT revision,enabled FROM context_options WHERE singleton=1').get();
    check(opt && Number.isSafeInteger(opt.revision) && [0, 1].includes(opt.enabled), invalid);
    saved.revision = opt.revision;
    saved.enabled = !!opt.enabled;
    for (const row of db.prepare('SELECT kind,target,tokens,compact FROM context_rules').all()) {
      const limit = { window: row.tokens, compact: row.compact };
      check(validLimit(limit) && (row.kind === 'model' ? modelId(row.target) :
        row.kind === 'provider' && valid(row.target)), invalid);
      (row.kind === 'model' ? saved.models : saved.providers).set(row.target, limit);
    }
    return saved;
  }
  const rules = () => fs.existsSync(storeFile()) ? database(storeFile(), read, false, true) : empty();
  const flags = r => ({ contextEnabled: r.enabled, contextRevision: r.revision });
  function describe() {
    const r = rules();
    return { ...flags(r), providers: r.providers };
  }
  async function catalog(ctx) {
    const models = new Map(), visited = new Set();
    let cursor = null;
    do {
      check(!visited.has(cursor), '模型列表分页异常。');
      visited.add(cursor);
      const page = await ctx.rpc('model/list', { cursor, limit: 100, includeHidden: false });
      for (const model of page.data) {
        const id = model.model || model.id;
        if (model.hidden || !modelId(id) || models.has(id)) continue;
        models.set(id, { id, name: model.displayName || id, selected: !!model.isDefault });
      }
      cursor = page.nextCursor;
    } while (cursor);
    return models;
  }
  async function control(ctx, cmd) {
    check(cmd.threadId == null, invalid);
    const list = await ctx.rpc('modelProvider/list');
    const toggle = cmd.op === 'contextToggle';
    const model = cmd.kind === 'model';
    check(toggle || model || cmd.kind === 'provider', invalid);
    const models = model && !toggle ? await catalog(ctx) : null;
    if (cmd.op !== 'contexts') {
      allowed(list);
      if (toggle) check(typeof cmd.enabled === 'boolean', invalid);
      else {
        check(cmd.op === 'contextSet' && (cmd.value === null || validLimit(cmd.value)), invalid);
        if (model) check(models.has(cmd.key), '模型不在当前列表。');
        else available(list, cmd.key);
      }
      ctx.guard();
      state(null, db => {
        db.exec('CREATE TABLE IF NOT EXISTS context_options(singleton INTEGER PRIMARY KEY CHECK(singleton=1),enabled INTEGER NOT NULL,revision INTEGER NOT NULL);' +
          'INSERT OR IGNORE INTO context_options VALUES(1,0,0);' +
          'CREATE TABLE IF NOT EXISTS context_rules(kind TEXT NOT NULL,target TEXT NOT NULL,tokens INTEGER NOT NULL,compact INTEGER,PRIMARY KEY(kind,target))');
        const before = read(db);
        check(before.revision === cmd.revision, '上下文设置已变化，请重新打开。');
        if (toggle) db.prepare('UPDATE context_options SET enabled=? WHERE singleton=1').run(+cmd.enabled);
        else {
          check(!model || before.enabled, '请先启用模型上下文。');
          if (cmd.value === null) db.prepare('DELETE FROM context_rules WHERE kind=? AND target=?').run(cmd.kind, cmd.key);
          else db.prepare('INSERT INTO context_rules(kind,target,tokens,compact) VALUES(?,?,?,?) ' +
            'ON CONFLICT(kind,target) DO UPDATE SET tokens=excluded.tokens,compact=excluded.compact')
            .run(cmd.kind, cmd.key, cmd.value.window, cmd.value.compact);
        }
        db.exec('UPDATE context_options SET revision=revision+1 WHERE singleton=1');
      }, false, true);
    }
    const r = rules();
    if (toggle || cmd.op === 'contextSet') return flags(r);
    const global = await host.getUserSavedConfiguration();
    ctx.guard();
    return { ...flags(r), managed: !list.canChangeDefault,
      globalWindow: size(global?.model_context_window) ? global.model_context_window : null,
      globalCompact: size(global?.model_auto_compact_token_limit) ? global.model_auto_compact_token_limit : null,
      items: model ? [...models.values()].map(m => ({ id: m.id, name: m.name, limit: r.models.get(m.id) || null })) :
        list.data.filter(p => valid(p.id)).map(p => ({ id: p.id, name: p.name || p.id, limit: r.providers.get(p.id) || null })) };
  }
  const active = r => r.providers.size > 0 || (r.enabled && r.models.size > 0);
  const pick = (r, provider, model) => (r.enabled && r.models.get(model)) || r.providers.get(provider) || null;
  const signature = v => v ? v.window + '/' + (v.compact ?? Math.floor(v.window * 0.85)) : '';
  function inject(params, v) {
    if (!v) return params;
    return { ...params, config: { ...params.config, model_context_window: v.window,
      model_auto_compact_token_limit: v.compact ?? Math.floor(v.window * 0.85) } };
  }
  async function resolve(ctx, provider, model) {
    const r = rules();
    if (!active(r)) return null;
    if (!provider) provider = (await ctx.rpc('modelProvider/list')).defaultProviderId;
    if (r.enabled && r.models.size && !model) {
      const saved = await host.getUserSavedConfiguration();
      ctx.guard();
      model = saved?.model || [...(await catalog(ctx)).values()].find(m => m.selected)?.id;
    }
    return pick(r, provider, model);
  }
  const modelFor = (p, thread) => p.collaborationMode?.settings?.model || p.model || p.config?.model || thread?.model;
  function remember(id, value) {
    if (!id) return;
    if (value) applied.set(id, value);
    else applied.delete(id);
  }
  // A resume of an already loaded thread does not change its engine config.
  // Track only acknowledged creations and cold resumes. Never mark a failed RPC.
  async function prepare(ctx, request, thread) {
    const p = request.params;
    const value = await resolve(ctx, p.modelProvider || p.config?.model_provider || thread?.modelProvider,
      modelFor(p, thread));
    if ((!thread || request.method === 'thread/fork' || thread.status?.type === 'notLoaded') &&
        (value || (request.method === 'thread/resume' && applied.has(p.threadId)))) {
      const key = String(request.id);
      const timer = setTimeout(() => opening.delete(key), 60000);
      timer.unref?.();
      opening.set(key, { value, timer });
    }
    return value ? { ...request, params: inject(p, value) } : request;
  }
  function acknowledge(response) {
    const key = String(response.id), slot = opening.get(key);
    if (!slot) return;
    clearTimeout(slot.timer);
    opening.delete(key);
    if (!response.error) remember(response.result?.thread?.id, slot.value);
  }
  return { control, describe, prepare, resolve, inject, signature, modelFor, acknowledge, remember,
    previous: id => applied.get(id) || null, relevant: id => applied.has(id) || active(rules()) };
}
module.exports = { createContextLimits };
