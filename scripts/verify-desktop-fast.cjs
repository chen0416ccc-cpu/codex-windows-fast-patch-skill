'use strict';

const assert = require('node:assert/strict');
const crypto = require('node:crypto');
const fs = require('node:fs');
const path = require('node:path');
const {moduleFactory} = require('./lib/desktop-module.cjs');
const desktop = require('./patch-desktop-261029.cjs');
const { readHeader } = require('./repack-project-archive-asar.cjs');
const { withAppServer } = require('./probe-repair-models.cjs');

const builds = {
  '26.1212.4238.0': {
    rules: ['async/317556.8353352932.js', '381f09033961f7893e81ab1dad1e1f3a7f2e7d120df77f09a597958dacc55c0b'],
    net: ['async/100879.5f5aefd9db.js', 'aa7d12391d56fbcd5b8a2137c724b2cced74fb5a3edfe1d55ad1693075da6e25'],
    requests: 4, speed: 'WO5N', requirements: 'B81s', memo: 'k0sT'
  },
  '26.1215.4371.0': {
    rules: ['25888.2a17f609e4.js', 'b42a14ccab59f1085cb245ed4e2e16ea5e1371b6ff30179748159243699f83b9'],
    net: ['async/141717.88562a96e2.js', 'b07c291e872adc5373b2e9094fb9d04460e7e8f0c4d546b9ae5c46b0d0ed82ba'],
    requests: 7, speed: 'Wm8S', requirements: 'kwco', memo: 'tB0X', errors: true
  }
};
// These builds ship the same pinned rules, network modules and Fast contracts.
for (const {version} of desktop.routingLayouts) builds[version] = builds['26.1215.4371.0'];
const published = Symbol('published host state');
const preference = Symbol('thread speed');

function readDesktop(input, version) {
  const load = read => loadDesktop(read, version);
  if (fs.statSync(input).isDirectory()) return load(file => fs.readFileSync(path.join(input, file), 'utf8'));
  const fd = fs.openSync(input, 'r');
  try {
    const { files, dataStart } = readHeader(fd);
    return load(file => {
      const entry = files.get(file);
      assert(entry && !entry.unpacked && entry.link === undefined && entry.size <= 32 * 1024 * 1024, file);
      const bytes = Buffer.alloc(entry.size);
      assert.equal(fs.readSync(fd, bytes, 0, bytes.length, dataStart + Number(entry.offset)), bytes.length);
      return bytes.toString('utf8');
    });
  } finally { fs.closeSync(fd); }
}

function loadDesktop(read, version) {
  const layout = desktop.layouts().find(p => p.version === version);
  const build = builds[version];
  assert(layout && build, 'Unsupported Desktop Fast replay version');
  function pinned(name, sha) {
    const src = read('webview/assets/' + name);
    assert.equal(crypto.createHash('sha256').update(src).digest('hex'), sha, name);
    return src;
  }
  function shared(kind) {
    const p = layout.files.find(f => f.edits.some(e => e.kind === kind));
    const src = read(p.file);
    desktop.restore(src, p);
    return src;
  }
  const rules = moduleFactory(pinned(...build.rules), 'eWgO')();
  const net = moduleFactory(pinned(...build.net), 'mGK9')({
    aPIw: {_: (_, v) => v}, WSqI: {_: state => { if (state.hasError) throw state.error; }},
    kfGJ: {f: 'local'}, q77y: {P: x => Promise.resolve(x)}
  });
  const auth = moduleFactory(shared('startup-sdk-budget'), 'MVV8')({V40u: {K: () => null}});
  const main = shared('custom-models');
  assert(main.includes('authLoading:Z.isLoading,authMethod:Z.authMethod') && main.includes('requiresAuth:Z.requiresAuth'));
  const speed = moduleFactory(main, 'l2g8')({eWgO: rules, [build.speed]: {Y: x => x}});
  const errors = build.errors ? moduleFactory(main, 'FaT4')().B : undefined;
  const ui = [], requests = [];
  for (const profile of layout.files.filter(p => p.localFast)) {
    const src = read(profile.file);
    assert.equal(desktop.transform(src, profile, []).status, 'already-patched', 'Fast overlay missing: ' + profile.file);
    if (profile.edits[0].kind === 'fast-ui') ui.push(moduleFactory(src, 'ipV4'));
    else requests.push(['G4w3', 'vbdk', 'PAzX'].map(id => moduleFactory(src, id)));
  }
  assert.deepEqual([ui.length, requests.length], [6, build.requests]);
  return {build, rules, net, auth, speed, ui, requests, errors};
}

function fixture() {
  return {
    account: {account: null, requiresOpenaiAuth: false}, method: null,
    requirements: {supportsIndependentSpeedModes: true, requirements: null},
    config: {model: 'fixture-fast', service_tier: 'priority'},
    models: [
      {id: 'fixture-standard', model: 'fixture-standard', isDefault: true, serviceTiers: []},
      {id: 'fixture-fast', model: 'fixture-fast', serviceTiers: [{id: 'priority', name: 'Fast'}]}
    ]
  };
}

async function readHost(request) {
  const {config} = await request('config/read', {cwd: process.cwd(), includeLayers: false});
  const account = await request('account/read', {refreshToken: false});
  const {authMethod} = await request('getAuthStatus', {includeToken: false, refreshToken: false});
  const requirements = await request('configRequirements/read', {});
  const catalog = await request('model/list', {includeHidden: true, limit: 200, modelProvider: config.model_provider});
  assert(catalog.nextCursor == null, 'Incomplete provider catalog');
  assert(authMethod !== undefined && typeof account?.requiresOpenaiAuth === 'boolean', 'Missing host auth state');
  return {account, method: authMethod, requirements, config, models: catalog.data};
}

function makeHost(bundle, state, options = {}) {
  const {account, method, requirements, config, models} = state;
  const {host = 'local', busy = false, pending = false, failed = false} = options;
  const auth = bundle.auth.Y({account, authMethod: method, isLoading: busy},
    {useCopilotAuthIfAvailable: false, isCopilotApiAvailable: false});
  const view = {...auth.authState, isLoading: auth.isLoading};
  const session = {authLoading: view.isLoading, authMethod: view.authMethod, requiresAuth: view.requiresAuth};
  const query = {data: requirements, isPending: pending, isLoadingError: failed};
  const client = {rpc: {subscribe: () => ({onRpcBroken() {}}), getAccount: () => account, getAuthMethod: () => method}};
  const api = {sendRequest: async method => { assert.equal(method, 'model/list'); return {data: models}; }};
  const pref = {type: 'fromConfig'};
  const scope = {
    get: key => key === published ? (options.noState ? null : session) : key === preference ? pref : client,
    query: {setData(key, args, value) {
      assert.equal(key, 'requirements');
      assert.equal(args.authMethod, view.authMethod);
      assert.equal(args.hostId, host);
      assert.equal(value, requirements);
    }}
  };
  const deps = {
    fo2r: {y: () => host, _: () => query}, h6fL: {t: () => view}, SPnB: {P: published},
    eWgO: bundle.rules, mGK9: bundle.net, [bundle.build.requirements]: {G: async () => requirements, b: 'requirements'},
    l2g8: bundle.speed, Biv6: {LW: preference}, Dgwo: {V: () => api}, N2rm: {i: 'local'},
    wCOm: {i: async () => ({config}), Y: x => x}, FaT4: {B: bundle.errors, E: async fn => (await fn({})).data},
    WFY2: {v: {error: msg => { throw Error(msg); }}}
  };
  const controls = bundle.ui.map(factory => {
    const cache = [];
    const hook = factory({...deps, [bundle.build.memo]: {c: size => { if (!cache.length) cache.push(...Array.from({length: size}, () => Symbol())); return cache; }}});
    return () => hook.B({hostId: host}).serviceTierAccess?.fast === true;
  });
  const paths = bundle.requests.map(([request, tiers, picker]) => {
    const G4w3 = request(deps);
    const vbdk = tiers({...deps, G4w3});
    return {gate: () => G4w3.q(scope, host), picker: picker({...deps, G4w3, vbdk})};
  });
  return {view, query, session, pref, scope, controls, paths};
}

function serviceTierIds(model) {
  return (model.serviceTiers ?? []).map(tier => tier.id);
}

async function verify(bundle, state) {
  const {models, config} = state;
  const configured = config.model == null ? models.find(m => m.isDefault) :
    models.find(m => m.model === config.model || m.id === config.model);
  assert(configured, 'Configured model is not in the provider catalog');
  assert(!configured.hidden, 'Configured model is hidden');
  const configuredModel = configured.model ?? configured.id;
  assert(configuredModel, 'Configured model has no identifier');
  const configuredServiceTiers = serviceTierIds(configured);
  const configuredSupportsPriority = configuredServiceTiers.includes('priority');

  // Keep the user's configured model intact. If it cannot advertise Fast, use a
  // visible priority-capable catalog model only to exercise the Desktop Fast
  // UI and request replay paths; the configured model's explicit Fast attempt
  // must still be rejected by the real bundle logic.
  let replay = configured;
  if (!configuredSupportsPriority) {
    const candidates = models.filter(model => !model.hidden && serviceTierIds(model).includes('priority'));
    replay = candidates.find(model => model.isDefault) ?? candidates[0];
    assert(replay, 'No visible catalog model advertises priority; cannot verify Desktop Fast replay');
  }
  const model = replay.model ?? replay.id;
  const serviceTiers = serviceTierIds(replay);
  assert(model && serviceTiers.includes('priority'), 'Fast replay model does not advertise priority');

  const {controls, paths, scope, pref} = makeHost(bundle, state);
  for (const enabled of controls) assert(enabled(), 'Desktop Fast menu unavailable');
  let fromConfig;
  for (const {picker} of paths) {
    pref.type = 'fromConfig';
    const effective = await picker.e(scope, 'local', configuredModel);
    if (config.service_tier === 'default') assert.equal(effective, null, 'Standard setting changed');
    if (config.service_tier === 'priority') assert.equal(effective, 'priority', 'Dropped configured Fast');
    if (fromConfig !== undefined) assert.equal(effective, fromConfig);
    fromConfig = effective;
    pref.type = 'standard';
    assert.equal(await picker.e(scope, 'local', model), null);
    pref.type = 'custom';
    pref.serviceTier = 'priority';
    assert.equal(await picker.e(scope, 'local', model), 'priority');
    const pick = (speed, target = model) => picker.d(scope, 'local', {model: target, speed});
    assert.equal(await pick('fast'), 'priority');
    assert.equal(await pick('standard'), null);
    if (!serviceTiers.includes('ultrafast')) await assert.rejects(() => pick('ultrafast'), /not available|does not advertise/);
    if (configuredSupportsPriority) {
      assert.equal(await pick('fast', configuredModel), 'priority');
    } else {
      await assert.rejects(() => pick('fast', configuredModel), /does not advertise/);
    }
    const standard = models.find(m => !serviceTierIds(m).includes('priority'));
    if (standard) await assert.rejects(() => pick('fast', standard.model ?? standard.id), /does not advertise/);
  }
  const visibleModels = models.filter(m => !m.hidden).map(m => ({
    id: m.id ?? m.model, serviceTiers: serviceTierIds(m)
  }));
  return {
    model, serviceTiers, replayModel: model,
    configuredModel, configuredServiceTiers, configuredSupportsPriority,
    visibleModels,
    ultrafastModels: visibleModels.filter(m => m.serviceTiers.includes('ultrafast')).map(m => m.id),
    desktopFast: {
      ui: controls.length, requests: paths.length, fromConfig, explicitFast: 'priority',
      configuredExplicitFast: configuredSupportsPriority ? 'priority' : 'rejected', standard: null
    }
  };
}

module.exports = function forVersion(version, run) {
  if (run) (async () => {
    const [input, flag, cli, ...extra] = process.argv.slice(2);
    assert(input && !extra.length && ((!flag && !cli) || (flag === '--cli' && cli)),
      'Pass an extracted root or webview.asar [--cli <registered codex.exe>]');
    const bundle = readDesktop(input, version);
    const state = cli ? await withAppServer(cli, readHost) : fixture();
    const result = await verify(bundle, state);
    console.log(JSON.stringify({...result, replay: cli ? 'local-read-only' : 'fixture'}));
  })().catch(error => { console.error(error.message); process.exitCode = 1; });
  return {loadDesktop: read => loadDesktop(read, version), readDesktop: input => readDesktop(input, version),
    makeHost, fixture, readHost, verify};
};

if (require.main === module) {
  const [version] = process.argv.splice(2, 1);
  assert(Object.hasOwn(builds, version), 'Unknown Desktop replay profile');
  module.exports(version, true);
}
