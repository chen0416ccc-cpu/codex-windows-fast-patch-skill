'use strict';

const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const desktop = require('./patch-desktop-261029.cjs');

async function checkReplay(plan, layout, root, models) {
  const unified = ['26.1218.5643.0', '26.1218.6710.0', '26.1218.14179.0'].includes(layout.version);
  const current = unified || layout.version === '26.1215.4371.0' || desktop.routingLayouts.some(l => l.version === layout.version);
  assert(current || layout.version === '26.1212.4238.0');
  const {loadDesktop, fixture, makeHost, verify, readHost} = require('./verify-desktop-fast.cjs')(layout.version);
  const candidates = new Map(plan.targets.map(t => [t.file, t.source]));
  const read = file => candidates.get(file) ?? fs.readFileSync(path.join(root, file), 'utf8');
  const legacy = new Map();
  let fastCount = 0;
  for (const p of layout.files.filter(p => p.localFast)) {
    const {input, source} = plan.targets.find(t => t.file === p.file);
    const specs = Array.isArray(p.localFast) ? p.localFast : [{kind: p.edits[0].kind}];
    fastCount += specs.length;
    const v2 = p.edits.reduce((text, edit) => text.replace(edit.before, () =>
      edit.after.replace('__MODELS_JSON__', () => JSON.stringify(models))), input);
    legacy.set(p.file, v2);
    if (Array.isArray(p.localFast)) {
      assert.equal(desktop.transform(v2, p, models, 'desktop').source, source);
      assert.equal(desktop.transform(input, p, models, 'desktop').source, source);
      assert.equal(desktop.transform(source, p, models, 'desktop').status, 'already-patched');
      assert.equal(desktop.transform(source, p, models, 'model-experience').source, source);
    } else {
      for (const scope of ['desktop', 'model-experience']) {
        assert.equal(desktop.transform(v2, p, models, scope).source, source);
        assert.equal(desktop.transform(input, p, models, scope).source, source);
        assert.equal(desktop.transform(source, p, models, scope).status, 'already-patched');
      }
    }
    assert.equal(desktop.restore(source, p), input);
    for (const bad of [source.replace('/*CWP_LOCAL_TIER_4238_V1*/', ''),
      source.replace('requiresAuth===false', 'requiresAuth!==true'), source + '\n']) {
      assert.throws(() => desktop.restore(bad, p), /Unsupported/);
    }
  }
  assert.equal(fastCount, unified ? 2 : current ? 13 : 10);
  assert.throws(() => loadDesktop(file => legacy.get(file) ?? read(file)), /Fast overlay missing/);
  const bundle = loadDesktop(read);
  const local = fixture();
  const disabled = {...local.requirements, requirements: {featureRequirements: {fast_mode: false}}};
  const blocked = {account: null, requiresOpenaiAuth: true};
  const apiKey = {account: {type: 'apiKey'}, requiresOpenaiAuth: true};
  const cases = [
    ['local', true, {}],
    ['login-required', false, {account: blocked}],
    ['missing-policy', false, {account: {account: null}}],
    ['loading', false, {}, {busy: true}],
    ['remote', false, {}, {host: 'other'}],
    ['missing-host', false, {}, {noState: true}, true],
    ['missing-config', false, {requirements: null}],
    ['independent-off', false, {requirements: {supportsIndependentSpeedModes: false}}],
    ['independent-unknown', false, {requirements: {}}],
    ['policy-denied', false, {requirements: disabled}],
    ['pending', true, {}, {pending: true}, false],
    ['query-error', true, {}, {failed: true}, false],
    ['unknown', false, {account: {...blocked, account: {type: 'unknown'}}}],
    ['apikey', true, {account: apiKey, method: 'apikey'}],
    ['apikey-policy', false, {account: apiKey, method: 'apikey', requirements: disabled}],
    ['chatgpt', true, {account: {...blocked, account: {type: 'chatgpt'}}, method: 'chatgpt'}],
    ['token', true, {account: blocked, method: 'personalAccessToken'}],
    ['bedrock', true, {account: {...blocked, account: {type: 'amazonBedrock'}}, method: 'amazonBedrock'}]
  ];
  for (const [label, allowed, fields, options, visible = allowed] of cases) {
    const {controls, paths} = makeHost(bundle, {...local, ...fields}, options);
    for (const enabled of controls) assert.equal(enabled(), visible, label + ' UI');
    for (const {gate} of paths) assert.equal((await gate())?.fast === true, allowed, label + ' request');
  }
  const {view, query, controls, session, paths} = makeHost(bundle, local);
  for (const enabled of controls) {
    view.isLoading = true; assert(!enabled());
    view.isLoading = false; assert(enabled());
    view.requiresAuth = true; assert(!enabled());
    view.requiresAuth = false; query.data = disabled; assert(!enabled());
    query.data = local.requirements; assert(enabled());
  }
  for (const {gate} of paths) {
    for (const key of ['authMethod', 'requiresAuth', 'authLoading']) {
      const former = session[key];
      session[key] = undefined; assert.equal(await gate(), null);
      session[key] = former; assert.equal((await gate()).fast, true);
    }
  }
  const responses = {
    'config/read': {config: {...local.config, model_provider: 'fixture'}},
    'account/read': local.account, getAuthStatus: {authMethod: null},
    'configRequirements/read': local.requirements, 'model/list': {data: local.models}
  };
  const live = await readHost(async (method, params) => {
    assert(Object.hasOwn(responses, method));
    if (method === 'model/list') assert.equal(params.modelProvider, 'fixture');
    if (method === 'getAuthStatus') assert.equal(params.includeToken, false);
    if (method === 'getAuthStatus' || method === 'account/read') assert.equal(params.refreshToken, false);
    return responses[method];
  });
  const verified = await verify(bundle, live);
  assert.equal(verified.model, 'fixture-fast');
  assert.equal(verified.replayModel, 'fixture-fast');
  assert.equal(verified.configuredModel, 'fixture-fast');
  assert.deepEqual(verified.configuredServiceTiers, ['priority']);
  assert.equal(verified.configuredSupportsPriority, true);
  assert.equal(verified.desktopFast.fromConfig, 'priority');
  assert.equal(verified.desktopFast.configuredExplicitFast, 'priority');
  await assert.rejects(verify(bundle, {...local, config: {model: 'unknown'}}), /not in the provider/);
  const fallbackDefault = await verify(bundle, {...local, config: {}});
  assert.equal(fallbackDefault.model, 'fixture-fast');
  assert.equal(fallbackDefault.configuredModel, 'fixture-standard');
  assert.deepEqual(fallbackDefault.configuredServiceTiers, []);
  assert.equal(fallbackDefault.configuredSupportsPriority, false);
  assert.equal(fallbackDefault.desktopFast.fromConfig, null);
  assert.equal(fallbackDefault.desktopFast.explicitFast, 'priority');
  assert.equal(fallbackDefault.desktopFast.configuredExplicitFast, 'rejected');
  const fallbackConfigured = await verify(bundle, {...local, config: {model: 'fixture-standard', service_tier: 'default'}});
  assert.equal(fallbackConfigured.model, 'fixture-fast');
  assert.equal(fallbackConfigured.configuredModel, 'fixture-standard');
  assert.equal(fallbackConfigured.configuredSupportsPriority, false);
  assert.equal(fallbackConfigured.desktopFast.fromConfig, null);
  assert.equal(fallbackConfigured.desktopFast.configuredExplicitFast, 'rejected');
  const preferredDefault = await verify(bundle, {
    ...local,
    config: {model: 'fixture-standard', service_tier: 'default'},
    models: [
      ...local.models,
      {id: 'fixture-fast-catalog', model: 'fixture-fast-catalog', serviceTiers: [{id: 'priority'}]},
      {id: 'fixture-default-fast', model: 'fixture-default-fast', isDefault: true, serviceTiers: [{id: 'priority'}]}
    ]
  });
  assert.equal(preferredDefault.model, 'fixture-default-fast');
  assert.equal(preferredDefault.configuredModel, 'fixture-standard');
  assert.equal(preferredDefault.desktopFast.configuredExplicitFast, 'rejected');
  await assert.rejects(verify(bundle, {
    ...local,
    config: {model: 'fixture-standard'},
    models: local.models.map(m => ({...m, serviceTiers: []}))
  }), /No visible catalog model advertises priority/);
  await assert.rejects(verify(bundle, {
    ...local,
    config: {model: 'fixture-standard'},
    models: local.models.map(m => m.model === 'fixture-fast' ? {...m, hidden: true} : m)
  }), /No visible catalog model advertises priority/);
  await assert.rejects(verify(bundle, {
    ...local,
    config: {model: 'fixture-standard'},
    models: local.models.map(m => m.model === 'fixture-standard' ? {...m, hidden: true} : m)
  }), /Configured model is hidden/);
  await assert.rejects(verify(bundle, {...local, requirements: disabled}), /menu unavailable/);
  await assert.rejects(verify(bundle, {...local, models: local.models.map(m => ({...m, hidden: true}))}), /hidden/);
  const standard = await verify(bundle, {...local, config: {...local.config, service_tier: 'default'}});
  assert.equal(standard.desktopFast.fromConfig, null);
  return {cases: cases.length, checks: cases.length * fastCount, memoTransitions: controls.length,
    v2Upgrades: legacy.size, speedPaths: paths.length};
}

module.exports = {checkReplay};
