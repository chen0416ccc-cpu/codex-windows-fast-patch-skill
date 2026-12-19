'use strict';

const assert = require('node:assert/strict');
const crypto = require('node:crypto');
const fs = require('node:fs');
const os = require('node:os');
const path = require('node:path');
const vm = require('node:vm');
const {EventEmitter} = require('node:events');
const {spawnSync} = require('node:child_process');
const desktop = require('./patch-desktop-261029.cjs');
const {patchSource: patchProxySource} = require('./patch-node-repl-proxy-env.cjs');

const root = process.argv[2];
assert(root, 'Pass the original extracted Desktop 26.1209.2770 or 26.1209.5187 ASAR');
const manifest = desktop.resolveManifest(rel => fs.existsSync(path.join(root, rel)));
assert(['26.1209.2770.0', '26.1209.5187.0'].includes(manifest.version));
const logger = manifest.version === '26.1209.5187.0' ? 'eqs' : 'eqn';
assert.equal(manifest.files.length, 22);
const models = ['fixture-model'];
const originals = new Map([...manifest.files, ...manifest.native].map(p =>
  [p.file, fs.readFileSync(path.join(root, p.file), 'utf8')]));
const allEdits = manifest.files.flatMap(p => p.edits);
const counts = Object.fromEntries(['fast-request', 'fast-ui', 'ultra', 'ultra-host'].map(kind =>
  [kind, allEdits.filter(e => e.kind === kind).length]));
assert.deepEqual(counts, {'fast-request': 9, 'fast-ui': 8, ultra: 1, 'ultra-host': 1});

function body(source, anchor, startMarker, endMarker, includeEnd = 1) {
  const at = source.indexOf(anchor), start = source.lastIndexOf(startMarker, at);
  const end = source.indexOf(endMarker, at) + includeEnd;
  assert(at >= 0 && start >= 0 && end > at, anchor);
  return source.slice(start, end);
}
function evaluate(expression, context = {}) { return vm.runInNewContext(expression, context); }

async function main() {
  for (const profile of manifest.files) {
    const source = originals.get(profile.file), patched = desktop.transform(source, profile, models);
    const syntax = spawnSync(process.execPath, ['--check', '--input-type=module'],
      {input: patched.source, encoding: 'utf8', windowsHide: true});
    assert.equal(syntax.status, 0, syntax.stderr?.slice(-1200));
    assert.equal(desktop.transform(patched.source, profile, models).status, 'already-patched');
    assert.throws(() => desktop.transform(source + '\n// drift', profile, models), /Unsupported/);
    assert.equal(desktop.transform(patched.source, profile, models, 'model-experience').source, patched.source);
    if (profile.edits.length > 1) {
      const edit = profile.edits.find(e => e.kind.startsWith('startup-')) ?? profile.edits[0];
      assert.throws(() => desktop.transform(source.replace(edit.before, edit.after), profile, models), /Unsupported/);
    }
    if (profile.proxyOnly) {
      const proxy = patchProxySource(source);
      assert.equal(proxy.status, 'patched');
      assert.equal(crypto.createHash('sha256').update(proxy.source).digest('hex'), profile.proxyOnly.sha256);
      assert.equal(desktop.restore(proxy.source, profile), source);
      assert.equal(desktop.transform(proxy.source, profile, models).source, patched.source);
      assert.throws(() => desktop.transform(proxy.source + '\n// drift', profile, models), /Unsupported/);
    }
    for (const edit of profile.edits) {
      if (edit.kind === 'custom-models') {
        const fn = body(source, edit.before,
          'function({additionalAvailableModels:e,apiKeyDaybreakSupported:t,authMethod:n,model:r})', '}({');
        const before = evaluate('(' + fn + ')');
        const after = evaluate('(' + fn.replace(edit.before,
          edit.after.replace('__MODELS_JSON__', JSON.stringify(models))) + ')');
        for (const [id, hidden, access, auth, daybreak, expected] of [
          ['fixture-model', true, undefined, 'apikey', false, true],
          ['unknown', true, undefined, 'apikey', false, false],
          ['unknown', false, undefined, 'apikey', false, true],
          ['codex-auto-review', false, undefined, 'apikey', false, false],
          ['fixture-model', true, ['restricted'], 'apikey', false, false],
          ['fixture-model', true, ['standard'], 'apikey', false, true],
          ['fixture-model', true, ['restricted'], 'apikey', true, true],
          ['fixture-model', true, ['restricted'], 'chatgpt', false, true],
        ]) {
          const args = {model: {model: id, hidden, availableAccessPrograms: {cyber: access}},
            authMethod: auth, apiKeyDaybreakSupported: daybreak};
          assert.equal(after(args), expected);
          if (id !== 'fixture-model') assert.equal(after(args), before(args));
        }
      }
      if (edit.kind === 'fast-request') {
        const fn = body(source, edit.before, 'async function(', '}})');
        assert(fn.length < 800);
        const auth = fn.match(/await \(0,(\w+)\.s\)/)[1];
        const requirements = fn.match(/await \(0,(\w+)\.Wr\)/)[1];
        const converter = fn.match(/\(0,(\w+)\.W6\)/)[1];
        for (const method of ['apikey', 'chatgpt', 'personalAccessToken', 'amazonBedrock']) {
          let calls = 0, cached = 0, converted = 0;
          const tiers = ['priority'];
          const context = {[auth]: {s: async () => method},
            [requirements]: {Wr: async () => { calls++; return tiers; }, b9: 'requirements'},
            [converter]: {W6: value => { converted++; assert.equal(value, tiers); return value; }}};
          const scope = {query: {setData(key, args, value) {
            cached++; assert.equal(key, 'requirements'); assert.equal(args.authMethod, method);
            assert.equal(args.hostId, 'local'); assert.equal(value, tiers);
          }}};
          assert.equal(await evaluate('(' + fn.replace(edit.before, edit.after) + ')', context)(scope, 'local'), tiers);
          assert.deepEqual([calls, cached, converted], [1, 1, 1]);
          if (method === 'apikey') assert.equal(await evaluate('(' + fn + ')', context)(scope, 'local'), null);
        }
      }
      if (edit.kind === 'fast-ui') {
        const fn = body(source, edit.before, 'U:function(', '}})').slice(2);
        const namespaces = {
          memo: fn.match(/\(0,(\w+)\.c\)\((\d+)\)/),
          auth: fn.match(/\(0,(\w+)\.tn\)/)[1],
          query: fn.match(/\(0,(\w+)\._U\)\((\w+)\.b9,/),
          host: fn.match(/\(0,(\w+)\.Ul\)\((\w+)\.Dc\)/),
          converter: fn.match(/\(0,(\w+)\.W6\)/)[1],
        };
        for (const method of ['apikey', 'chatgpt', 'personalAccessToken', 'amazonBedrock']) {
          for (const [loading, pending, data] of [[false, false, ['priority']], [true, false, ['priority']],
            [false, true, ['priority']], [false, false, null]]) {
            let converted = 0;
            const context = {};
            const put = (ns, values) => Object.assign(context[ns] ??= {}, values);
            put(namespaces.memo[1], {c: () => Array(+namespaces.memo[2]).fill(Symbol())});
            put(namespaces.auth, {tn: () => ({authMethod: method, isLoading: loading})});
            put(namespaces.query[1], {_U: () => ({data, isPending: pending})});
            put(namespaces.query[2], {b9: 'requirements'});
            put(namespaces.host[1], {Ul: () => 'local'});
            put(namespaces.host[2], {Dc: 'host'});
            put(namespaces.converter, {W6: value => { converted++; return value; }});
            const result = evaluate('(' + fn.replace(edit.before, edit.after) + ')', context)({hostId: 'local'});
            assert.equal(result.isLoading, loading || pending);
            assert.equal(result.serviceTierAccess, !loading && !pending ? data : null);
            assert.equal(converted, Number(!loading && !pending && data !== null));
          }
        }
      }
      if (edit.kind === 'ultra') {
        for (const enabled of [false, true]) for (const custom of [false, true]) for (const gate of [false, true]) {
          const config = {model_provider: 'configured'}, provider = 'conversation';
          const context = {i: enabled, A: config, w: provider, S: {JW: 'gate'}, m: () => gate,
            f: {cc: (actualConfig, actualProvider) => {
              assert.equal(actualConfig, config); assert.equal(actualProvider, provider); return custom;
            }}};
          assert.equal(evaluate(edit.after, context), enabled && (custom || gate));
        }
      }
      if (edit.kind === 'ultra-host') {
        for (const custom of [false, true]) for (const gate of [false, true]) {
          const config = {model_provider: 'configured'};
        const value = evaluate('({' + edit.after + '})', {m: config, t: {}, ng: {ie: () => gate},
            tk: {cc: value => { assert.equal(value, config); return custom; }}});
          assert.equal(value.includeUltraReasoningEffort, custom || gate);
        }
      }
      if (manifest.version === '26.1209.5187.0' && ['browser-in-app', 'browser-external', 'computer-use'].includes(edit.kind)) {
        for (const [pending, allowed, expected] of [[true, false, 'loading'], [false, false, 'config-requirement-disabled'],
          [false, true, 'available']]) {
          const context = {
            'browser-in-app': {I: true, k: pending, D: allowed, x: false},
            'browser-external': {C: true, O: pending, R: allowed, N: false, I: 'electron'},
            'computer-use': {T: true, L: pending, C: false, U: allowed, S: 'windows'},
          };
          assert.equal(evaluate(edit.after, context[edit.kind]), expected);
        }
      }
      if (edit.kind === 'startup-sdk-budget') {
        for (const platform of ['Win32', 'MacIntel']) {
          let options, loading = true;
          await evaluate(edit.after, {navigator: {platform}, n: {loadingStatus: 'Loading',
            initializeAsync: value => { options = value; return Promise.resolve(); }},
            r: {Log: {error() {}}}, a: value => { loading = value; }});
          assert.equal(options?.timeoutMs, platform === 'Win32' ? 2000 : undefined);
          assert.equal(loading, false);
        }
      }
      if (edit.kind === 'locale') {
        let reads = 0;
        assert.equal(evaluate(edit.after, {M: {get: () => { reads++; return false; }}}), true);
        assert.equal(reads, 1);
      }
      if (edit.kind === 'startup-renderer-diagnostics') {
        if (manifest.version === '26.1209.2770.0') {
          assert(source.includes('eqr=(0,tk.vB9)("graphics-prewarmer")'));
          assert.equal(edit.legacyAfter.replace('eqr().warning', 'eqn().warning'), edit.after);
          const previous = patched.source.replace(edit.after, edit.legacyAfter);
          assert(previous.includes('eqr().warning("windows_renderer_process_gone"'));
          assert.equal(desktop.restore(previous, profile), source);
          assert.equal(desktop.transform(previous, profile, models).source, patched.source);
          assert.throws(() => desktop.restore(previous + '\n// drift', profile), /Unsupported/);
        }
        assert(source.includes(logger + '=(0,tk.vB9)("window-manager")') ||
          source.includes(logger + '().warning("Failed to reload crashed window"'));
        const start = patched.source.indexOf('installWebContentsDiagnostics(e,t){');
        const end = patched.source.indexOf('maybeRecoverFromRendererCrash(e,t){', start);
        for (const [reason, quitting, logged, fatal] of [['crashed', false, 1, 1], ['oom', false, 1, 1],
          ['killed', false, 1, 0], ['clean-exit', false, 0, 0], ['crashed', true, 0, 0]]) {
          const logs = [], fatals = [], messages = [], contents = new EventEmitter(); contents.id = 2;
          const manager = evaluate('({' + patched.source.slice(start, end) + '})', {
            [logger]: () => ({warning: (...args) => logs.push(args)}), ck: value => value});
          Object.assign(manager, {options: {errorReporter: {reportFatal: value => fatals.push(value)}},
            isAppQuitting: quitting, appBadgeCounts: new Map(), rendererRecoveryAttempts: new Set(),
            readyWebContentsIds: new Set([2]), maybeRecoverFromRendererCrash: () => true,
            isPageWindow: () => false, sendMessageToWebContents: (_, value) => messages.push(value)});
          manager.installWebContentsDiagnostics({id: 1, webContents: contents, isDestroyed: () => true}, 'primary');
          contents.emit('render-process-gone', {}, {reason, exitCode: 3});
          assert.equal(logs.length, logged); assert.equal(fatals.length, fatal); assert.equal(messages.length, fatal);
          if (logged) {
            assert.equal(logs[0][1].safe.windowId, 1); assert.equal(logs[0][1].safe.webContentsId, 2);
            assert.deepEqual(Object.keys(logs[0][1].sensitive), []);
          }
        }
      }
    }
  }
  for (const profile of manifest.native) {
    const source = originals.get(profile.file);
    assert.equal(crypto.createHash('sha256').update(source).digest('hex'), profile.sha256);
    for (const witness of profile.witnesses) assert(source.includes(witness), witness);
  }
  const fixture = fs.mkdtempSync(path.join(os.tmpdir(), 'codex-desktop-261209-'));
  try {
    const work = path.join(fixture, 'asar'), backup = path.join(fixture, 'originals');
    for (const [file, source] of originals) {
      fs.mkdirSync(path.dirname(path.join(work, file)), {recursive: true}); fs.writeFileSync(path.join(work, file), source);
    }
    desktop.patchFiles(work, backup, models, true);
    assert(!fs.existsSync(backup));
    const last = manifest.files.at(-1).file;
    fs.appendFileSync(path.join(work, last), 'drift');
    assert.throws(() => desktop.patchFiles(work, backup, models), /Unsupported/);
    assert(!fs.existsSync(backup));
    assert.equal(fs.readFileSync(path.join(work, manifest.files[0].file), 'utf8'), originals.get(manifest.files[0].file));
    fs.writeFileSync(path.join(work, last), originals.get(last));
    const proxyProfile = manifest.files.find(profile => profile.proxyOnly);
    assert(proxyProfile, 'Missing pinned proxy-only composition fixture');
    const proxyTarget = path.join(work, proxyProfile.file);
    const proxyOnly = patchProxySource(originals.get(proxyProfile.file)).source;
    fs.writeFileSync(proxyTarget, proxyOnly);
    desktop.patchFiles(work, backup, models, false, 'model-experience');
    assert.equal(fs.readFileSync(proxyTarget, 'utf8'), proxyOnly);
    assert(desktop.patchFiles(work, backup, models, false, 'model-experience').files.every(p => p.status === 'already-patched'));
    desktop.patchFiles(work, backup, models);
    assert.equal(fs.readFileSync(proxyTarget, 'utf8'),
      desktop.transform(originals.get(proxyProfile.file), proxyProfile, models).source);
    assert.equal(fs.readFileSync(path.join(backup, proxyProfile.file), 'utf8'), originals.get(proxyProfile.file));
    assert(desktop.patchFiles(work, backup, models).files.every(p => p.status === 'already-patched'));
    assert.equal(desktop.patchFiles(work, backup, ['updated-model'], false, 'model-experience').files.filter(p => p.status === 'patched').length, 1);
  } finally { fs.rmSync(fixture, {recursive: true, force: true}); }
  console.log(JSON.stringify({version: manifest.version, files: manifest.files.length, native: manifest.native.length,
    counts, accessProgramsPreserved: true, pendingRequirementsPreserved: true, conversationProviderPreserved: true,
    rendererRecoveryPreserved: true, preflightAtomic: true, modelUpdates: true, proxyOnlyUpgrade: true}));
}
main().catch(error => { console.error(error.stack?.slice(-2000) ?? error.message); process.exitCode = 1; });
