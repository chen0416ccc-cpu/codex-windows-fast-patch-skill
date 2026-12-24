'use strict';

// Evidence only. No extraction, executing app code, profile writes or deployment.
const fs = require('node:fs');
const path = require('node:path');
const crypto = require('node:crypto');
const assert = require('node:assert/strict');
const desktop = require('./patch-desktop-261029.cjs');
const routing = require('./patch-provider-routing.cjs');
const {readHeader} = require('./repack-project-archive-asar.cjs');
const sha = bytes => crypto.createHash('sha256').update(bytes).digest('hex');
const family = file => file.replace(/([.-])[0-9a-f]{8,}(?=\.js$)/i, '$1*');

function examine(root, references = desktop.layouts()) {
  const entries = new Map(), cache = new Map(), archives = [];
  for (const archive of ['app.asar', 'webview.asar']) {
    const source = path.join(root, archive);
    if (archive === 'webview.asar' && !fs.existsSync(source)) continue;
    const fd = fs.openSync(source, 'r');
    try {
      const {files} = readHeader(fd);
      archives.push({archive, files: files.size});
      for (const [name, entry] of files) {
        assert(!entries.has(name), 'Overlapping archive entries');
        entries.set(name, {archive, digest: entry.integrity?.hash});
      }
    } finally { fs.closeSync(fd); }
  }
  function read(file) {
    if (!cache.has(file)) {
      const bytes = routing.readEntry(path.join(root, entries.get(file).archive), file);
      cache.set(file, {file, bytes, sha256: sha(bytes)});
    }
    return cache.get(file);
  }
  // Rank by shipped paths and header digests only. Re-read the actual bytes
  // for the closest reference. A tie is visible and cannot authorize writes.
  const ranked = references.map(layout => {
    let score = 0;
    for (const p of [...layout.files, ...layout.native]) {
      if (entries.has(p.file)) score += 1 + Number(entries.get(p.file).digest === p.sha256);
    }
    return {layout, score};
  }).sort((a,b) => b.score - a.score || b.layout.version.localeCompare(a.layout.version, 'en', {numeric:true}));
  assert(ranked.length, 'Missing comparison profiles');
  const {layout, score} = ranked[0];
  function delta(p, kind) {
    const expected = p.sha256 ?? p.digest;
    const result = {kind, file: p.file, expected};
    const sameName = entries.get(p.file);
    const candidates = [...entries].filter(([file, info]) => file !== p.file &&
      (info.digest === expected || (family(file) === family(p.file) && file.endsWith('.js'))));
    if (sameName) {
      const {bytes, sha256} = read(p.file);
      result.actual = sha256;
      if (p.archive && sameName.archive !== p.archive) return {...result, state: 'wrong-archive'};
      if (sha256 === expected && (!p.witnesses || p.witnesses.every(w => bytes.includes(w)))) return null;
      try {
        if (kind === 'provider') {
          const state = routing.transform(p, bytes);
          if (state.patched || state.stale || state.prior || p.sharedDesktop) return null;
        } else {
          const original = desktop.restore(bytes.toString('utf8'), layout.files.find(t => t.file === p.file) || p);
          if (sha(original) === expected && (!p.witnesses || p.witnesses.every(w => original.includes(w)))) return null;
        }
      } catch { /* keep the exact difference */ }
    }
    const options = [...(sameName ? [p.file] : []), ...candidates.map(([file]) => file)];
    const anchors = kind === 'provider' ? p.edits.map(([before]) => before) : p.edits?.map(e => e.before) ?? p.witnesses;
    return {...result, state: options.length > 1 ? 'ambiguous' : sameName ? 'changed' : options.length ? 'renamed' : 'missing',
      candidateCount: options.length, candidates: options.slice(0, 5).map(file => {
        const {bytes, sha256} = read(file);
        const text = bytes.toString('utf8');
        const unique = anchors.filter(a => text.includes(a) && text.indexOf(a) === text.lastIndexOf(a)).length;
        return {file, sha256, sameBytes: sha256 === expected, uniqueAnchors: unique, expectedAnchors: anchors.length};
      })};
  }
  const compare = (items, kind) => {
    const differences = items.map(p => delta(p, kind)).filter(Boolean);
    return {matched: items.length - differences.length, total: items.length, differences};
  };
  const targets = compare(layout.files, 'desktop'), native = compare(layout.native, 'native');
  const modules = routing.profilesForVersion(layout.version);
  const provider = compare(modules, 'provider');
  if (!provider.differences.length) {
    const states = modules.map(p => routing.transform(p, read(p.file).bytes));
    provider.generation = routing.classify(states) || 'mixed';
  }
  const chrome = path.join(root, 'plugins/openai-bundled/plugins/chrome');
  const chromeEvidence = {};
  for (const [key, rel] of Object.entries({installer:'scripts/installManifest.mjs', host:'extension-host/windows/x64/extension-host.exe'})) {
    const file = path.join(chrome, rel);
    if (fs.existsSync(file)) chromeEvidence[key] = sha(fs.readFileSync(file));
  }
  const metadata = path.join(chrome, '.codex-plugin/plugin.json');
  if (fs.existsSync(metadata)) chromeEvidence.version = JSON.parse(fs.readFileSync(metadata, 'utf8')).version;
  return {readOnly:true, archives, reference:layout.version, tiedReferences:ranked.filter(x => x.score === score).map(x => x.layout.version),
    targets, native, provider, chrome:chromeEvidence,
    next:'Compare changed code and callers, validate the local candidate and rerun the requested workflows. This report cannot authorize a write.'};
}

module.exports = {examine};
if (require.main === module) {
  const [root, flag, version, ...extra] = process.argv.slice(2);
  assert(root && !extra.length && (!flag || (flag === '--reference' && version)), 'Pass the resources directory [--reference <version>]');
  const profiles = desktop.layouts().filter(l => !version || l.version === version);
  console.log(JSON.stringify(examine(root, profiles), null, 2));
}
