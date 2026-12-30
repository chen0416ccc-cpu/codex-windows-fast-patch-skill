'use strict';

const fs = require('node:fs');
const path = require('node:path');
const crypto = require('node:crypto');
const assert = require('node:assert/strict');
const manifest = require('./desktop-261029-profiles.json');
const desktop261103 = require('./desktop-261103-profiles.json');
const desktop2611034239 = require('./desktop-2611034239-profiles.json');
const desktop2611037773 = require('./desktop-2611037773-profiles.json');
const desktop2611066628 = require('./desktop-2611066628-profiles.json');
const desktop26112312889 = require('./desktop-26112312889-profiles.json');
const desktop2612015006 = require('./desktop-2612015006-profiles.json');
const desktop2612092770 = require('./desktop-2612092770-profiles.json');
const desktop2612095187 = require('./desktop-2612095187-profiles.json');
const desktop2612122500 = require('./desktop-2612122500-profiles.json');
const desktop2612154371 = require('./desktop-2612154371-profiles.json');
const desktop2612152850 = require('./desktop-2612152850-profiles.json');
const desktop2612185643 = require('./desktop-2612185643-profiles.json');
const desktop2612186710 = require('./desktop-2612186710-profiles.json');
const desktop26121814179 = require('./desktop-26121814179-profiles.json');
const { profiles: projectProfiles, relativePath: projectPath } = require('./patch-project-archive-state.cjs');
const modelExperienceKinds = new Set(['custom-models', 'fast-request', 'fast-ui', 'ultra', 'ultra-host', 'automation-tier']);

const hash = value => crypto.createHash('sha256').update(value).digest('hex');
const escape = value => value.replace(/[.*+?^${}()|[\]\\]/g, '\\$&');

function replaceOnce(source, before, after) {
  assert.equal(source.split(before).length - 1, 1, 'Expected one complete patch anchor');
  return source.replace(before, () => after);
}

// Reviewed model-only deltas. One entry feeds detection, replay and routing.
// Never load candidates from the Desktop installation or a user-writable cache.
const desktop2612155372 = require('./desktop-2612155372-profiles.json');
const variants = require('./desktop-2612155372-model-variants.json');
const modelKey = 'webview/assets/async/749749.fcffb33be0.js';
const routingLayouts = [desktop2612155372];
for (const {version, file, sha256} of variants) {
  assert(/^\d+\.\d+\.\d+\.0$/.test(version) && /^webview\/assets\/async\/\d+\.[a-f0-9]+\.js$/.test(file) &&
    /^[a-f0-9]{64}$/.test(sha256), 'Invalid reviewed model variant');
  assert(!routingLayouts.some(p => p.version === version || p.files[modelKey].file === file), 'Duplicate model variant');
  routingLayouts.push({version, files: {...desktop2612155372.files, [modelKey]: {file, sha256}}});
}

function layouts() {
  return [manifest, desktop261103, desktop2611034239, desktop2611037773, desktop2611066628, desktop26112312889, desktop2612015006, desktop2612092770, desktop2612095187, desktop2612122500, desktop2612152850, { ...desktop2612154371,
    variants: routingLayouts,
  }, desktop2612185643, desktop2612186710, desktop26121814179].flatMap(layout => [
    { version: layout.version, files: layout.files, native: layout.native },
    ...(layout.variants ?? []).map(variant => {
      const swap = profile => variant.files[profile.file] ? { ...profile, ...variant.files[profile.file] } : profile;
      return { version: variant.version, files: layout.files.map(swap), native: layout.native.map(swap) };
    }),
  ]);
}

function resolveManifest(hasFile) {
  const matches = layouts().filter(layout => layout.files.every(profile => hasFile(profile.file)));
  if (matches.length !== 1) throw new Error(`Expected one complete supported desktop layout, found ${matches.length}`);
  return matches[0];
}

function validateModels(models) {
  assert(Array.isArray(models) && models.length > 0 && models.every(model =>
    typeof model === 'string' && /^[A-Za-z0-9][A-Za-z0-9._:/-]{0,199}$/.test(model)), 'Pass nonempty model identifiers');
  return [...new Set(models)];
}

function selectEdits(profile, scope) {
  assert(['desktop', 'model-experience', 'bundled-marketplace'].includes(scope), 'Unsupported desktop patch scope');
  return scope === 'desktop' ? profile.edits : profile.edits.filter(edit => scope === 'model-experience' ?
    modelExperienceKinds.has(edit.kind) : edit.kind.startsWith('bundled-'));
}

// Keep the marker shared with earlier installations so their overlays are reversible.
const localFastTag = '/*CWP_LOCAL_TIER_4238_V1*/';

// These additional edits form one reversible unit on top of a pinned V2 asset.
// Never infer a local provider from a null auth method alone.
function localFastEntries(profile) {
  if (!profile.localFast) return [];
  if (Array.isArray(profile.localFast)) return profile.localFast;
  assert.equal(profile.edits.length, 1);
  return [{ kind: profile.edits[0].kind, ...profile.localFast }];
}

function localFastEdits(profile, selectedEdits = profile.edits) {
  const activeKinds = new Set(selectedEdits.map(edit => edit.kind));
  const pairs = [];
  for (const spec of localFastEntries(profile)) {
    if (!activeKinds.has(spec.kind)) continue;
    const edit = profile.edits.find(candidate => candidate.kind === spec.kind);
    assert(edit, `Missing ${spec.kind} edit for localFast`);
    const {host, view, gate, loading, data, pending, error, method, config} = spec;
    if (spec.kind === 'fast-ui') {
      // Recompute after the memoized method check: loading and policy can change
      // without the auth method ever changing from null.
      const tail = `${loading}=!!${view}?.isLoading||${gate}&&${pending};`;
      const ready = `"local"===${host}&&${view}?.authMethod===null&&${view}.requiresAuth===false&&` +
        `${view}.isLoading===false&&!${error}&&!${pending}&&${data}?.supportsIndependentSpeedModes===true`;
      pairs.push([',' + tail, `;${localFastTag}${gate}=${gate}||(${ready});let ${tail}`]);
      continue;
    }
    assert.equal(spec.kind, 'fast-request');
    // Each pinned fast-request copy reuses the loader name for the inner auth method.
    const state = `${config}=${method}("${spec.requirements ?? 'B81s'}")`;
    const published = spec.published ?? 'SPnB';
    const fetch = `let ${data}=await ${config}.G(e,t,{priority:"critical"});`;
    const guard = 'cwpLocal?.authLoading===false&&cwpLocal.authMethod===null&&cwpLocal.requiresAuth===false';
    pairs.push(
      [state + ';' + method + '.d(t,{},{q:', state + `,cwpSpeedState=${method}("${published}");${method}.d(t,{},{q:`],
      [edit.after, localFastTag + `const cwpLocal=${method}===null&&t==="local"?e.get(cwpSpeedState.P):null;` +
        edit.after.replace(')return null;', `&&!(${guard}))return null;`)],
      [fetch + 'return e.query', fetch + `if(cwpLocal&&${data}?.supportsIndependentSpeedModes!==true)return null;return e.query`],
    );
  }
  return pairs;
}

// The shared host can already carry a full or marketplace-only repair from
// before automation tier inheritance. Never accept a subset of the tier edits.
function desktopEditSets(profile) {
  const sets = [profile.edits, profile.edits.filter(edit => !edit.kind?.startsWith('startup-'))];
  if (profile.edits.some(edit => edit.kind === 'automation-tier')) {
    sets.push(...sets.map(edits => edits.filter(edit => edit.kind !== 'automation-tier')));
  }
  sets.push(selectEdits(profile, 'model-experience'));
  return sets.filter(edits => edits.length);
}

function restoreState(source, profile) {
  if (source.includes('/*cwfp-routing-')) {
    const routing = require('./provider-6710.cjs');
    if (profile.file === routing.main.file && profile.sha256 === routing.main.sha256) {
      const { clean, edits } = routing.unwrap(source);
      const state = restoreState(clean, profile);
      return { ...state, projectEdits: [...state.projectEdits, ...edits] };
    }
  }
  const membership = projectProfiles.find(candidate => candidate.kind === 'project-membership' &&
    projectPath(candidate) === profile.file && candidate.sha256.includes(profile.sha256));
  const states = [{ source, projectEdits: [] }];
  if (membership) {
    try {
      states.push({ source: [...membership.edits].reverse().reduce((text, [before, after]) =>
        replaceOnce(text, after, before), source), projectEdits: membership.edits });
    } catch {}
  }
  // An opt-in membership edit may coexist, but must restore the same pinned hash.
  for (const state of states) {
    const sourceHash = hash(state.source);
    if (sourceHash === profile.sha256) return { original: state.source, appliedEdits: [], projectEdits: state.projectEdits };
    // The targeted proxy patch uses a different quote style. Only upgrade a pinned complete asset.
    if (profile.proxyOnly?.sha256 === sourceHash) {
      const proxyEdit = profile.edits.find(edit => edit.kind === 'proxy-env');
      assert(proxyEdit, 'Missing proxy edit in desktop profile');
      const original = replaceOnce(state.source, profile.proxyOnly.after, proxyEdit.before);
      assert.equal(hash(original), profile.sha256, 'Restored proxy-only file hash differs');
      return { original, appliedEdits: [proxyEdit], projectEdits: state.projectEdits };
    }
    for (const edits of desktopEditSets(profile)) {
      let original = state.source;
      try {
        if (profile.localFast && original.includes(localFastTag)) {
          for (const [before, after] of localFastEdits(profile, edits).reverse()) {
            original = replaceOnce(original, after, before);
          }
        }
        for (const edit of [...edits].reverse()) {
          if (edit.after.includes('__MODELS_JSON__')) {
            const [prefix, suffix] = edit.after.split('__MODELS_JSON__');
            const matches = [...original.matchAll(new RegExp(escape(prefix) + '(\\[[^\\r\\n]*?\\])' + escape(suffix), 'g'))];
            assert.equal(matches.length, 1, 'Expected one pinned model override');
            validateModels(JSON.parse(matches[0][1]));
            original = replaceOnce(original, matches[0][0], edit.before);
          } else {
            // Upgrade the exact old discovery overlay only after restoring the full pinned hash.
            const applied = original.includes(edit.after) ? edit.after : edit.legacyAfter ?? edit.after;
            original = replaceOnce(original, applied, edit.before);
          }
        }
        assert.equal(hash(original), profile.sha256, 'Restored file hash differs');
        return { original, appliedEdits: edits, projectEdits: state.projectEdits };
      } catch {}
    }
  }
  throw new Error(`Unsupported or partial desktop asset ${profile.file}: ${hash(source)}`);
}

function restore(source, profile) {
  return restoreState(source, profile).original;
}

function transform(source, profile, models, scope = 'desktop') {
  const requested = selectEdits(profile, scope);
  const { original, appliedEdits, projectEdits } = restoreState(source, profile);
  // A targeted model update must not remove an existing complete desktop patch.
  const edits = profile.edits.filter(edit => requested.includes(edit) || appliedEdits.includes(edit));
  let desktop = edits.reduce((text, edit) => replaceOnce(text, edit.before,
    edit.after.replace('__MODELS_JSON__', () => JSON.stringify(models))), original);
  if (profile.localFast && edits.length) {
    for (const [before, after] of localFastEdits(profile, edits)) desktop = replaceOnce(desktop, before, after);
  }
  const output = projectEdits.reduce((text, [before, after]) => replaceOnce(text, before, after), desktop);
  return { original, source: output, status: source === output ? 'already-patched' : 'patched' };
}

function planFiles(root, models, scope = 'desktop') {
  models = validateModels(models);
  const layout = resolveManifest(rel => fs.existsSync(path.join(root, rel)));
  const targets = new Map();
  for (const profile of layout.files) {
    if (!selectEdits(profile, scope).length) continue;
    assert(!targets.has(profile.file), 'Overlapping patch profiles');
    const input = fs.readFileSync(path.join(root, profile.file), 'utf8');
    targets.set(profile.file, { file: profile.file, input, kinds: [...new Set(selectEdits(profile, scope).map(edit => edit.kind))],
      ...transform(input, profile, models, scope) });
  }
  const native = layout.native.map(profile => {
    let source = targets.get(profile.file)?.original ?? fs.readFileSync(path.join(root, profile.file), 'utf8');
    const desktopProfile = layout.files.find(target => target.file === profile.file);
    if (desktopProfile) source = restore(source, desktopProfile);
    assert.equal(hash(source), profile.sha256, `Unsupported native asset: ${profile.file}`);
    for (const witness of profile.witnesses) assert(source.includes(witness), `Missing native behavior in ${profile.file}`);
    return { file: profile.file, status: 'already-open-native', sha256: profile.sha256 };
  });
  return { version: layout.version, targets: [...targets.values()], native };
}

function patchFiles(root, backupRoot, models, checkOnly = false, scope = 'desktop') {
  const plan = planFiles(root, models, scope);
  if (!checkOnly) {
    for (const target of plan.targets) {
      assert.equal(fs.readFileSync(path.join(root, target.file), 'utf8'), target.input, 'Target changed during preflight');
      const backup = path.join(backupRoot, target.file);
      if (fs.existsSync(backup)) assert.equal(hash(fs.readFileSync(backup)), hash(target.original), 'Existing original backup differs');
    }
    for (const target of plan.targets.filter(target => target.status === 'patched')) {
      const backup = path.join(backupRoot, target.file);
      fs.mkdirSync(path.dirname(backup), { recursive: true });
      if (!fs.existsSync(backup)) fs.writeFileSync(backup, target.original, { flag: 'wx', flush: true });
    }
    for (const target of plan.targets.filter(target => target.status === 'patched')) {
      fs.writeFileSync(path.join(root, target.file), target.source, { encoding: 'utf8', flush: true });
    }
  }
  return { version: plan.version, scope, files: plan.targets.map(target => ({ file: target.file,
    status: target.status, kinds: target.kinds, sha256: hash(target.source) })), native: plan.native };
}

module.exports = { manifest, routingLayouts, layouts, resolveManifest, modelExperienceKinds, desktopEditSets, validateModels, restore, transform, planFiles, patchFiles };
if (require.main === module) {
  if (process.argv.length === 4 && process.argv[2] === '--identify') {
    const has = file => fs.existsSync(path.join(process.argv[3], file));
    const matches = layouts().filter(l => l.files.some(p => p.edits.some(e => e.kind === 'custom-models') && has(p.file)));
    assert(matches.length <= 1, 'Ambiguous Desktop model assets. Inspect both archives before patching.');
    const version = matches[0]?.version;
    const split = version && layouts().findIndex(l => l.version === version) >= layouts().findIndex(l => l.version === desktop26112312889.version);
    const replay = ['26.1212.4238.0', '26.1215.4371.0', ...routingLayouts.map(l => l.version), desktop2612185643.version, desktop2612186710.version, desktop26121814179.version].includes(version);
    console.log(JSON.stringify({version: version || null, split: !!split, replay}));
    return;
  }
  const [root, backupRoot, modelsJson, ...flags] = process.argv.slice(2);
  assert(root && backupRoot && modelsJson && flags.every(flag => ['--check', '--model-experience', '--bundled-marketplace'].includes(flag)) &&
    new Set(flags).size === flags.length && !(flags.includes('--model-experience') && flags.includes('--bundled-marketplace')),
    'Usage: patch-desktop-261029.cjs <extracted-asar> <backup-root> <models.json> [--check] [--model-experience | --bundled-marketplace]');
  console.log(JSON.stringify(patchFiles(root, backupRoot, JSON.parse(fs.readFileSync(modelsJson, 'utf8').replace(/^\uFEFF/, '')),
    flags.includes('--check'), flags.includes('--model-experience') ? 'model-experience' :
      flags.includes('--bundled-marketplace') ? 'bundled-marketplace' : 'desktop')));
}
