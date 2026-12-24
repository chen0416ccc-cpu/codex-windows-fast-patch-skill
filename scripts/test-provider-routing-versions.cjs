'use strict';

// Optionally pass one or more profile=resources-directory pairs (stock, v1..v8,
// stale-current, current). No archives are written. Each supplied input must
// converge to the same six modules within each supported family of builds.
const assert = require('node:assert/strict');
const path = require('node:path');
const desktop = require('./patch-desktop-261029.cjs');
const { profiles, readEntry, transform, classify, inspect, patch } = require('./patch-provider-routing.cjs');
const cases = {
  stock: ['stock', 'stock', 'stock', 'stock', 'stock', 'stock'],
  v1: ['v1', 'v1', 'v1', 'stock', 'stock', 'stock'],
  v2: ['v2', 'v2', 'v2', 'stock', 'stock', 'stock'],
  v3: ['v3', 'v2', 'v2', 'stock', 'stock', 'stock'],
  v4: ['v3', 'v4', 'v2', 'v4', 'stock', 'stock'],
  v5: ['v3', 'v4', 'v5', 'v4', 'stock', 'stock'],
  v6: ['v6', 'v4', 'v6', 'v4', 'stock', 'stock'],
  v7: ['v7', 'v7', 'v7', 'v7', 'v7', 'v7'],
  v8: ['v8', 'v8', 'v8', 'v8', 'v8', 'v8'],
  'stale-current': ['stale-current', 'stale-current', 'stale-current', 'stale-current', 'stale-current', 'stale-current'],
  current: ['current', 'current', 'current', 'current', 'current', 'current']
};
const allowed = new Map(Object.entries(cases).map(([name, states]) => [states.join('/'), name]));
let combinations = 0;
function matrix(states = []) {
  if (states.length === profiles.length) {
    const plan = states.map(s => ({ patched: s === 'current', stale: s === 'stale-current',
      prior: s === 'stock' || s === 'stale-current' ? null : s }));
    const expectedProfile = allowed.get(states.join('/')) ||
      (states.every(s => s === 'current' || s === 'stale-current') && states.includes('stale-current') ? 'stale-current' : null);
    assert.equal(classify(plan), expectedProfile);
    combinations++;
    return;
  }
  for (const s of new Set(Object.values(cases).map(row => row[states.length]))) matrix([...states, s]);
}
matrix();
assert.equal(classify([]), null);
assert.equal(classify(profiles.slice(1)), null);
console.log('PASS profile matrix', combinations, 'combinations,', allowed.size, 'supported');
function testSharedChunk(p) {
  const profile = p.sharedDesktop;
  const text = p.bytes.toString();
  const original = desktop.restore(text, profile);
  const routeOnly = transform(p, Buffer.from(original)).bytes;
  for (const scope of ['desktop', 'model-experience']) {
    const apply = src => desktop.transform(src, profile, ['fixture-model'], scope).source;
    const desktopFirst = transform(p, Buffer.from(apply(original))).bytes.toString();
    const routingFirst = apply(routeOnly.toString());
    assert.equal(desktopFirst, routingFirst, 'Installation order changed shared bytes');
    const changed = desktop.transform(desktopFirst, profile, ['other-model'], 'model-experience').source;
    assert.equal(desktop.restore(changed, profile), original);
    assert(transform(p, Buffer.from(changed)).patched);
    assert(changed.includes('other-model'));
    assert.throws(() => desktop.restore(changed + ' ', profile));
  }
  for (const damaged of [text.replace('cwfpSwap=', 'cwfpSwapX='), text.replace('/*cwfp-end-1*/', '')]) {
    assert.notEqual(damaged, text);
    assert.throws(() => desktop.restore(damaged, profile));
    assert.throws(() => transform(p, Buffer.from(damaged)));
  }
  return routeOnly;
}

const expected = new Map();
for (const pair of process.argv.slice(2)) {
  const pos = pair.indexOf('=');
  const name = pair.slice(0, pos);
  assert(pos > 0 && Object.hasOwn(cases, name) && pair.slice(pos + 1), 'Use profile=resources-directory');
  const app = path.join(pair.slice(pos + 1), 'app.asar');
  const { plan, root, from, profile } = inspect(app);
  assert.equal(from, name);
  const bytes = plan.map((p, i) => {
    const damaged = readEntry(path.join(root, p.archive), p.file);
    damaged[0] ^= 1;
    assert.throws(() => transform(p, damaged));
    const repeat = transform(p, p.bytes);
    assert(repeat.patched && repeat.bytes.equals(p.bytes));
    if (name === 'current') {
      const mixed = plan.slice();
      mixed[i] = { patched: false };
      assert.equal(classify(mixed), null);
    }
    // Other Desktop options may legitimately differ on the shared chunk.
    return p.sharedDesktop ? testSharedChunk(p) : p.bytes;
  });
  if (name === 'current') assert.equal(patch(app, null, profile).status, 'already-patched');
  assert.throws(() => patch(app, null, 'wrong-build'), /Package build differs/);
  const key = plan[0].digest;
  const baseline = expected.get(key);
  if (baseline) bytes.forEach((b, i) => assert(b.equals(baseline[i]), 'Mismatched module ' + plan[i].file));
  expected.set(key, bytes);
  console.log('PASS', profile, name, '6 modules, idempotency, mutation and version checks');
}
