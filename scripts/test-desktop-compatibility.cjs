'use strict';

// Hide the installed release, identify its delta, then recompute the local
// candidate from the older reference. Never write into either input directory.
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const {examine} = require('./inspect-desktop-compatibility.cjs');
const desktop = require('./patch-desktop-261029.cjs');
const routing = require('./patch-provider-routing.cjs');
const [resources, candidate] = process.argv.slice(2);
assert(resources, 'Pass the stock resources directory [combined candidate resources directory]');
const app = path.join(resources, 'app.asar');
const {profile, tabs} = routing.routingLayout(app);
const layouts = desktop.layouts();
const previous = layouts.slice(0, layouts.findIndex(l => l.version === profile));
const layout = layouts.find(l => l.version === profile);
if (profile === '26.1218.6710.0') {
  const old = examine(resources, previous);
  assert.notEqual(old.reference, profile);
  assert(old.targets.differences.length > 0 && old.provider.differences.length > 0);
  const stock = examine(resources);
  assert.equal(stock.reference, profile);
  assert.equal(stock.targets.matched, 5);
  assert.equal(stock.native.matched, 5);
  assert.equal(stock.provider.matched, 6);
  assert.equal(stock.provider.generation, 'stock');
  assert.throws(() => routing.patch(app, null, old.reference), /Package build differs/);
  console.log('PASS consolidated layout, shared module and previous reference mismatch');
} else {
  assert(previous.some(l => l.version === '26.1215.5372.0'), 'Use a later model-only variant for the holdout');
  const report = examine(resources, previous);
  assert.notEqual(report.reference, profile);
  assert.equal(report.targets.differences.length, 1);
  assert.equal(report.native.matched, 5);
  assert.equal(report.provider.matched, 6);
  assert.equal(report.provider.generation, 'stock');
  const [change] = report.targets.differences;
  assert.equal(change.state, 'renamed');
  assert.equal(change.candidateCount, 1);
  const [found] = change.candidates;
  assert.equal(found.file, tabs);
  assert.equal(found.uniqueAnchors, found.expectedAnchors);
  const model = previous.find(l => l.version === report.reference).files.find(f => f.file === change.file);
  const inferred = {...model, file:found.file, sha256:found.sha256};
  const original = routing.readEntry(path.join(resources, 'webview.asar'), found.file).toString();
  const transformed = desktop.transform(original, inferred, ['fixture-model']);
  assert.equal(transformed.status, 'patched');
  assert.equal(desktop.restore(transformed.source, inferred), original);
  assert.equal(desktop.transform(transformed.source, inferred, ['fixture-model']).status, 'already-patched');
  assert.throws(() => desktop.transform(original + ' ', inferred, ['fixture-model']), /Unsupported/);
  assert.throws(() => routing.patch(app, null, report.reference), /Package build differs/);
  assert.equal(examine(resources).targets.matched, 18);
  console.log(JSON.stringify({holdout:profile, reference:report.reference, inferred:found.file, anchors:found.uniqueAnchors,
    recovered:true, driftRejected:true, wrongBuildRejected:true}));
}
if (candidate) {
  const out = examine(candidate);
  assert.equal(out.targets.matched, layout.files.length);
  assert.equal(out.native.matched, 5);
  assert.equal(out.provider.generation, 'current');
  assert.equal(routing.patch(path.join(candidate, 'app.asar'), null, profile).status, 'already-patched');
  for (const p of layout.files) {
    const archive = p.file.startsWith('webview/') ? 'webview.asar' : 'app.asar';
    const content = routing.readEntry(path.join(candidate, archive), p.file).toString();
    assert.notEqual(desktop.restore(content, p), content, p.file + ' remained stock');
    assert.equal(desktop.restore(content, p), routing.readEntry(path.join(resources, archive), p.file).toString());
  }
}
if (candidate) console.log('PASS combined candidate restored to original assets');
