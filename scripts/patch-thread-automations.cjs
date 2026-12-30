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
profiles.push({
  version: '26.1201.5006.0',
  file: '.vite/build/early-bootstrap-404-fd300e48c0169945.js',
  sha256: 'afb6ba9b734e79b37d20b8f92f9c934ece86e9baf1098f180c3771155b686363',
  native: true,
  witnesses: [
    '- If the user asks for scheduled check-ins on a specific job or task, set up the automation in the current chat by default. Include any stopping condition in the prompt and verify that scheduling succeeded.',
    '- If the user asks you to monitor a job or task without requesting a schedule, keep checking in the current task without creating an automation. Follow through when the requested condition is met.',
  ],
});
profiles.push({
  version: '26.1209.2770.0',
  file: '.vite/build/early-bootstrap-868-c7d409e86af173dd.js',
  sha256: '97996c3266867ae37d90c5e6f63f942b850f3e129dae491ea32f582c433698bd',
  native: true,
  witnesses: profiles.find(profile => profile.native).witnesses,
});
profiles.push({
  version: '26.1209.5187.0',
  file: '.vite/build/early-bootstrap-868-5a8e7e8421f5d280.js',
  sha256: '2f6885c5b5faab19b877632af4d464954720c17300d7f31f7f7706dc76366c0f',
  native: true,
  witnesses: profiles.find(profile => profile.native).witnesses,
});
// These builds moved the native instructions into the shared Desktop host.
const sharedHosts = [
  require('./desktop-2612122500-profiles.json'),
  require('./desktop-2612152850-profiles.json'),
  require('./desktop-2612185643-profiles.json'),
  require('./desktop-2612186710-profiles.json'),
  require('./desktop-26121814179-profiles.json'),
  ...require('./patch-desktop-261029.cjs').layouts().filter(layout =>
    ['26.1215.4371.0', '26.1215.5372.0'].includes(layout.version)),
].map(layout => {
  const host = layout.files.find(p => p.edits.some(e => e.kind === 'bundled-deep-research'));
  const entry = {
    version: layout.version, file: host.file, sha256: host.sha256,
    native: true, witnesses: profiles.find(profile => profile.native).witnesses,
  };
  profiles.push(entry);
  return { host, entry };
});
const before = '- Do not create an automation to track a specific job or task through a milestone, failure, or completion. If the user asks you to watch a run or task to completion, keep checking in the current task and follow through when the requested condition is met.';
const after = '- When the user explicitly asks for scheduled or recurring follow-ups on a specific job or task, use a heartbeat automation attached to the current chat through the Automations tool. Include the requested cadence and stop condition in its prompt, and pause or delete it when that condition is met. Use a standalone cron automation only when the user explicitly asks for independent runs. For an ordinary request to watch a run to completion without scheduled follow-ups, keep checking in the current task.';
const hash = value => crypto.createHash('sha256').update(value).digest('hex');

function replaceOnce(source, from, to) {
  assert.equal(source.split(from).length, 2, 'Expected exactly one thread automation instruction');
  return source.replace(from, () => to);
}

function transform(source, profile) {
  for (const { host, entry } of sharedHosts) {
    if (profile && profile.file !== host.file) continue;
    let original;
    try { original = require('./patch-desktop-261029.cjs').restore(source, host); } catch {}
    if (original) {
      assert.equal(hash(original), (profile ?? entry).sha256);
      for (const witness of entry.witnesses) assert(source.includes(witness), 'Missing native thread automation instruction');
      return { original, source, status: 'already-open-native' };
    }
  }
  const projectEdits = [
    require('./project-26112312889-profiles.json')[0].edits,
    require('./project-2612015006-profiles.json')[0].edits,
    require('./project-2612095187-profiles.json')[0].edits,
  ];
  for (const overlays of [[], ...projectEdits]) {
    try {
      const normalized = [...overlays].reverse().reduce((text, [before, after]) => replaceOnce(text, after, before), source);
      const selected = profile ?? profiles.find(p => hash(normalized) === p.sha256 ||
        !p.native && normalized.includes(after) && hash(normalized.replace(after, before)) === p.sha256);
      if (!selected) continue;
      if (selected.native) {
        assert.equal(hash(normalized), selected.sha256, 'Unsupported or partial thread automation asset');
        for (const witness of selected.witnesses) assert(normalized.includes(witness), 'Missing native thread automation instruction');
        return { original: normalized, source, status: 'already-open-native' };
      }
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
