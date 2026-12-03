'use strict';

const assert = require('node:assert/strict');
const crypto = require('node:crypto');
const fs = require('node:fs');
const path = require('node:path');

const profile = {
  version: '26.1103.4239.0',
  file: '.vite/build/early-bootstrap-339-ce026819bf837ba7.js',
  sha256: '3147715e4f64625f331cacd455d3474dcaa368da7579b8ed69f3d8b746509ad8',
};
const profiles = [profile, {"version": "26.1103.7773.0", "file": ".vite/build/early-bootstrap-339-8b97a30a8b57b9dd.js", "sha256": "fc074730e0934afbfc1a974e8435670c44a4980015b5468114d9e827d7ced0bd"}, {"version": "26.1106.6628.0", "file": ".vite/build/early-bootstrap-631-8a15b3cfc1548366.js", "sha256": "6220f9e2c741a3a1b474a6635e7b9132313b09db81b333392b8d1e5b9fad5c9b"}];
profiles.push({"version": "26.1123.12889.0", "file": ".vite/build/early-bootstrap-404-b151dd911ce8411b.js", "sha256": "22ce0573b867ce897a7cbe7d650d29b2aa8b38c2b721f1828d716a1f190ba454"});
const before = '- Do not create an automation to track a specific job or task through a milestone, failure, or completion. If the user asks you to watch a run or task to completion, keep checking in the current task and follow through when the requested condition is met.';
const after = '- When the user explicitly asks for scheduled or recurring follow-ups on a specific job or task, use a heartbeat automation attached to the current chat through the Automations tool. Include the requested cadence and stop condition in its prompt, and pause or delete it when that condition is met. Use a standalone cron automation only when the user explicitly asks for independent runs. For an ordinary request to watch a run to completion without scheduled follow-ups, keep checking in the current task.';
const hash = value => crypto.createHash('sha256').update(value).digest('hex');

function replaceOnce(source, from, to) {
  assert.equal(source.split(from).length, 2, 'Expected exactly one thread automation instruction');
  return source.replace(from, () => to);
}

function transform(source, profile) {
  const projectEdits = [require('./project-26112312889-profiles.json')[0].edits];
  for (const overlays of [[], ...projectEdits]) {
    try {
      const normalized = [...overlays].reverse().reduce((text, [before, after]) => replaceOnce(text, after, before), source);
      const selected = profile ?? profiles.find(p => hash(normalized) === p.sha256 ||
        normalized.includes(after) && hash(normalized.replace(after, before)) === p.sha256);
      if (!selected) continue;
      let original = normalized;
      if (hash(original) !== selected.sha256) {
        original = replaceOnce(normalized, after, before);
        assert.equal(hash(original), selected.sha256, 'Unsupported or partial thread automation asset');
      }
      const output = overlays.reduce((text, [before, after]) => replaceOnce(text, before, after), replaceOnce(original, before, after));
      return { original, source: output, status: source === output ? 'already-patched' : 'patched' };
    } catch {}
  }
  throw new Error('Unsupported or partial thread automation asset');
}

function patchFiles(root, backupRoot, checkOnly = false) {
  const matches = profiles.filter(p => fs.existsSync(path.join(root, p.file)));
  assert.equal(matches.length, 1, "Expected one complete thread automation layout");
  const profile = matches[0];
  const target = path.join(root, profile.file);
  const input = fs.readFileSync(target, 'utf8');
  const result = transform(input, profile);
  if (!checkOnly && result.status === 'patched') {
    const backup = path.join(backupRoot, profile.file);
    assert.equal(fs.readFileSync(target, 'utf8'), input, 'Target changed during preflight');
    if (fs.existsSync(backup)) {
      assert.equal(hash(fs.readFileSync(backup)), profile.sha256, 'Existing original backup differs');
    } else {
      fs.mkdirSync(path.dirname(backup), {recursive: true});
      fs.writeFileSync(backup, result.original, {flag: 'wx', flush: true});
    }
    fs.writeFileSync(target, result.source, {encoding: 'utf8', flush: true});
  }
  return {version: profile.version, file: profile.file, status: result.status, sha256: hash(result.source)};
}

module.exports = {profile, profiles, transform, patchFiles};
if (require.main === module) {
  const [root, backupRoot, ...flags] = process.argv.slice(2);
  assert(root && backupRoot && (flags.length === 0 || flags.length === 1 && flags[0] === '--check'),
    'Usage: patch-thread-automations.cjs <extracted-asar> <backup-root> [--check]');
  console.log(JSON.stringify(patchFiles(root, backupRoot, flags.includes('--check'))));
}
