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
  const profiles = layout.files.filter(f => f.localFast);
  const expected = version.startsWith('26.1212.') ? 4 : 7;
  assert.equal(profiles.filter(f => f.edits[0].kind === 'fast-request').length, expected);
  assert.equal(profiles.length, expected + 6);
  const cases = [
    ['local', true, {}], ['remote', false, {host: 'remote'}],
    ['login required', false, {requiresAuth: true}], ['loading', false, {loading: true}],
    ['unknown login policy', false, {requiresAuth: undefined}],
    ['no independent speed', false, {speed: false}], ['missing flag', false, {speed: undefined}],
    ['policy denied', false, {allowed: false}], ['unspecified method', false, {method: undefined}],
    ['unknown method', false, {method: 'unknown'}], ['API key', true, {method: 'apikey', requiresAuth: true}],
    ['API key policy denied', false, {method: 'apikey', allowed: false}]
  ];
  for (const profile of profiles) {
    const raw = fs.readFileSync(path.join(root, profile.file), 'utf8');
    const [edit] = profile.edits;
    const v2 = raw.replace(edit.before, edit.after);
    const {source} = desktop.transform(raw, profile, []);
    assert.equal(desktop.restore(source, profile), raw);
    assert.equal(desktop.transform(source, profile, []).status, 'already-patched');
    assert.equal(desktop.transform(v2, profile, [], 'model-experience').source, source);
    assert.throws(() => desktop.restore(source.replace('requiresAuth===false', 'requiresAuth!==true'), profile));
    const ui = edit.kind === 'fast-ui';
    const factory = moduleFactory(source, ui ? 'ipV4' : 'G4w3');
    for (const [label, expectedFast, overrides] of cases) {
      const {method, host, loading, requiresAuth, speed, allowed} = {
        method: null, host: 'local', loading: false, requiresAuth: false, speed: true, allowed: true, ...overrides
      };
      const data = {supportsIndependentSpeedModes: speed, allowed};
      const view = {authMethod: method, requiresAuth, isLoading: loading};
      const requirements = {G: async () => data};
      const memo = {c: n => Array.from({length: n}, () => Symbol())};
      const deps = {
        eWgO: {W: value => ({fast: value.allowed})}, mGK9: {s: async () => method},
        B81s: requirements, kwco: requirements, k0sT: memo, tB0X: memo,
        h6fL: {t: () => view}, fo2r: {y: () => host, _: () => ({data, isPending: false, isLoadingError: false})}
      };
      const scope = {get: () => ({authMethod: method, requiresAuth, authLoading: loading}), query: {setData() {}}};
      const mod = factory(deps);
      const result = ui ? mod.B({hostId: host}).serviceTierAccess : await mod.q(scope, host);
      assert.equal(result?.fast === true, expectedFast, profile.file + ' ' + label);
    }
  }
  return {version, assets: profiles.length, checks: cases.length * profiles.length};
}
module.exports = {checkLocalGates};
if (require.main === module) {
  checkLocalGates(...process.argv.slice(2)).then(console.log, error => {
    console.error(error.stack?.slice(-1200));
    process.exitCode = 1;
  });
}