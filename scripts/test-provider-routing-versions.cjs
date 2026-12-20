'use strict';

// Optionally pass one or more profile=resources-directory pairs (stock, v1..v8,
// stale-current, current). No archives are written. Each supplied input must
// converge to the same six modules, even when installed from an older UI build.
const assert = require('node:assert/strict');
const path = require('node:path');
const { profiles, readEntry, transform, classify } = require('./patch-provider-routing.cjs');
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
let expected;
for (const pair of process.argv.slice(2)) {
  const pos = pair.indexOf('=');
  const name = pair.slice(0, pos);
  assert(pos > 0 && Object.hasOwn(cases, name) && pair.slice(pos + 1), 'Use profile=resources-directory');
  const plan = profiles.map(p => {
    const input = readEntry(path.join(pair.slice(pos + 1), p.archive), p.file);
    const output = transform(p, input);
    const damaged = Buffer.from(input);
    damaged[0] ^= 1;
    assert.throws(() => transform(p, damaged));
    return output;
  });
  assert.equal(classify(plan), name);
  const bytes = plan.map(p => p.bytes);
  if (expected) bytes.forEach((b, i) => assert(b.equals(expected[i]), 'Mismatched module ' + profiles[i].file));
  expected = bytes;
  console.log('PASS', name, '6 modules and 6 mutation checks');
}
