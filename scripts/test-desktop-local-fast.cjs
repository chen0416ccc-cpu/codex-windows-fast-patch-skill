'use strict';

const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const desktop = require('./patch-desktop-261029.cjs');
const {moduleFactory} = require('./lib/desktop-module.cjs');

// Test each shared asset directly. The host and feature-policy dependencies here
// are fixtures. Full Desktop and actual provider acceptance are separate.
async function checkLocalGates(version, root) {
  const layout = desktop.layouts().find(l => l.version === version);
  assert(layout && root, 'Pass a supported version and original extracted assets');
  const unified = ['26.1218.5643.0', '26.1218.6710.0', '26.1218.14179.0'].includes(version);
  const profiles = layout.files.filter(f => f.localFast);
  const allSpecs = profiles.flatMap(f => (Array.isArray(f.localFast) ? f.localFast : [{kind: f.edits[0].kind}]).map(spec => ({profile: f, spec})));
  const expectedReq = unified ? 1 : version.startsWith('26.1212.') ? 4 : 7;
  const expectedUi = unified ? 1 : 6;
  assert.equal(allSpecs.filter(({spec}) => spec.kind === 'fast-request').length, expectedReq);
  assert.equal(allSpecs.length, expectedReq + expectedUi);
  const cases = [
    ['local', true, {}], ['remote', false, {host: 'remote'}],
    ['login required', false, {requiresAuth: true}], ['loading', false, {loading: true}],
    ['unknown login policy', false, {requiresAuth: undefined}],
    ['no independent speed', false, {speed: false}], ['missing flag', false, {speed: undefined}],
    ['policy denied', false, {allowed: false}], ['unspecified method', false, {method: undefined}],
    ['unknown method', false, {method: 'unknown'}], ['API key', true, {method: 'apikey', requiresAuth: true}],
    ['API key policy denied', false, {method: 'apikey', allowed: false}]
  ];
  const models = ['fixture-model'];
  for (const profile of profiles) {
    const raw = fs.readFileSync(path.join(root, profile.file), 'utf8');
    const v2 = profile.edits.reduce((text, edit) => text.replace(edit.before, () =>
      edit.after.replace('__MODELS_JSON__', () => JSON.stringify(models))), raw);
    const {source} = desktop.transform(raw, profile, models);
    assert.equal(desktop.restore(source, profile), raw);
    assert.equal(desktop.transform(source, profile, models).status, 'already-patched');
    if (Array.isArray(profile.localFast)) {
      assert.equal(desktop.transform(v2, profile, models, 'desktop').source, source);
      assert.equal(desktop.transform(source, profile, models, 'model-experience').source, source);
    } else {
      assert.equal(desktop.transform(v2, profile, models, 'model-experience').source, source);
    }
    assert.throws(() => desktop.restore(source.replace('requiresAuth===false', 'requiresAuth!==true'), profile));
    const specs = Array.isArray(profile.localFast) ? profile.localFast : [{kind: profile.edits[0].kind}];
    for (const spec of specs) {
      const ui = spec.kind === 'fast-ui';
      const modId = unified ? (ui ? 'mh0N' : 'E8TH') : (ui ? 'ipV4' : 'G4w3');
      const factory = moduleFactory(source, modId);
      for (const [label, expectedFast, overrides] of cases) {
        const {method, host, loading, requiresAuth, speed, allowed} = {
          method: null, host: 'local', loading: false, requiresAuth: false, speed: true, allowed: true, ...overrides
        };
        const data = {supportsIndependentSpeedModes: speed, allowed};
        const view = {authMethod: method, requiresAuth, isLoading: loading};
        const requirements = {G: async () => data};
        const memo = {c: n => Array.from({length: n}, () => Symbol())};
        const deps = {
          eWgO: {W: value => ({fast: value.allowed})}, AxrN: {W: value => ({fast: value.allowed})},
          mGK9: {s: async () => method}, INXi: {s: async () => method},
          B81s: requirements, kwco: requirements, HnyO: requirements,
          k0sT: memo, tB0X: memo,
          h6fL: {t: () => view}, zrxW: {t: () => view},
          fo2r: {y: () => host, _: () => ({data, isPending: false, isLoadingError: false})},
          KQsa: {y: () => host, _: () => ({data, isPending: false, isLoadingError: false})}
        };
        const scope = {get: () => ({authMethod: method, requiresAuth, authLoading: loading}), query: {setData() {}}};
        const mod = factory(deps);
        const result = ui ? mod.B({hostId: host}).serviceTierAccess : await mod.q(scope, host);
        assert.equal(result?.fast === true, expectedFast, profile.file + ' ' + spec.kind + ' ' + label);
      }
    }
  }
  return {version, assets: allSpecs.length, checks: cases.length * allSpecs.length};
}
module.exports = {checkLocalGates};
if (require.main === module) {
  checkLocalGates(...process.argv.slice(2)).then(console.log, error => {
    console.error(error.stack?.slice(-1200));
    process.exitCode = 1;
  });
}