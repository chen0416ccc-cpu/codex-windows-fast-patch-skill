'use strict';

const assert = require('node:assert/strict');
const vm = require('node:vm');
const fs = require('node:fs');
const path = require('node:path');
const os = require('node:os');
const {EventEmitter} = require('node:events');
const {spawnSync} = require('node:child_process');
const desktop = require('./patch-desktop-261029.cjs');
const heartbeat = require('./patch-thread-automations.cjs');
const project = require('./patch-project-archive-state.cjs');
const {patchSource} = require('./patch-node-repl-proxy-env.cjs');

const root = process.argv[2];
assert(root, 'Pass extracted originals for Desktop 26.1218.6710.0 or 26.1218.14179.0');
const models = ['fixture-model'];
const plan = desktop.planFiles(root, models);
const expected = fs.existsSync(path.join(root, 'webview/assets/async/509236.1786ba97b3.js')) ? '26.1218.14179.0' : '26.1218.6710.0';
assert.equal(plan.version, expected);
assert.equal(plan.targets.length, 5);
assert.equal(plan.native.length, 5);
const layout = desktop.layouts().find(p => p.version === plan.version);
const count = kind => plan.targets.filter(t => t.kinds.includes(kind)).length;
assert.deepEqual([count('fast-request'), count('fast-ui')], [1, 1]);
const evaluate = (expression, context) => vm.runInNewContext(expression, context);

async function checkRequest(source) {
  const fn = source.match(/async function\(e,t\)\{let (\w)=await (\w)\.s\(e,t\);if\("apikey"!==.{1,220}?await (\w)\.G\(.{1,145}?,(\w)\.W\(\w\)\}/);
  assert(fn);
  const [, , auth, req, convert] = fn;
  for (const method of ['apikey', 'chatgpt', 'personalAccessToken', 'amazonBedrock', null, 'unknown']) {
    let calls = 0;
    const supported = method && method !== 'unknown';
    const tiers = ['priority'];
    const ctx = {[auth]: {s: async () => method}, [req]: {b: 'requirements', G: async () => tiers},
      [convert]: {W: value => value}};
    const scope = {query: {setData(key, args, value) {
      calls++; assert.equal(key, 'requirements'); assert.equal(args.authMethod, method);
      assert.equal(args.hostId, 'local'); assert.equal(value, tiers);
    }}};
    assert.equal(await evaluate('(' + fn[0] + ')', ctx)(scope, 'local'), supported ? tiers : null);
    assert.equal(calls, supported ? 1 : 0);
  }
}

function checkUi(source) {
  const fn = source.match(/function \w\(e\)\{return"chatgpt"===e[^}]+CODEX_SERVICE_TIER_UI_V2[^}]+\}/);
  assert(fn);
  const enabled = evaluate('(' + fn[0] + ')');
  for (const value of [null, undefined, 'unknown', 'chatgpt', 'personalAccessToken', 'amazonBedrock', 'apikey']) {
    assert.equal(enabled(value), ['chatgpt', 'personalAccessToken', 'amazonBedrock', 'apikey'].includes(value));
  }
}

async function automationRequests(host, supportsTurnTier) {
  const m = {model: 'fixture-model', reasoningEffort: 'high'};
  const slice = (start, end) => {
    const i = host.indexOf(start), j = host.indexOf(end, i);
    assert(i >= 0 && j > i, start);
    return host.slice(i, j);
  };
  // Run the actual request builders, before additional context is attached.
  const thread = slice('o={model:m.model,modelProvider:null,cwd:e', ';return s.startThread(o)').slice(2);
  const cron = slice('let X=ua({threadId:W,', ',{automationRun:').slice('let X=ua('.length);
  const hb = slice('async function({shouldPropagate:e,automation:t', ',{automationRun:');
  const tE = {gH: () => 'flags', xk: 'auto'};
  const params = [
    await evaluate('(async () => (' + thread + '))()', {m, tE, e: 'cwd', F: {}, n: {}, i: {},
      uX: {k: async () => ({})}, t: {}, s: {}, g: {}, O: 'instructions'}),
    evaluate('(' + cron + ')', {m, tE, W: 'thread', t: 'scheduled', B: {cwd: 'cwd'}, V: {},
      G: null, K: null, J: []}),
    await evaluate('(' + hb + ');return g})', {tE, cE: () => supportsTurnTier, ua: value => value})({
      appServerConnection: {}, threadId: 'thread', runTrigger: 'scheduled', model: m.model,
      effort: m.reasoningEffort, collaborationMode: {mode: 'default'},
    }),
  ];
  return JSON.parse(JSON.stringify(params));
}

async function checkAutomationTiers({input, source}, profile) {
  const tier = profile.edits.filter(e => e.kind === 'automation-tier');
  const prior = tier.reduce((text, edit) => text.replace(edit.after, edit.before), source);
  assert.equal(desktop.transform(prior, profile, models).source, source);
  const targeted = desktop.transform(input, profile, models, 'model-experience').source;
  assert.equal(desktop.restore(targeted, profile), input);
  assert.equal(desktop.transform(prior, profile, models, 'model-experience').source, source);
  assert.equal(desktop.transform(prior, profile, models, 'bundled-marketplace').source, prior);
  for (const edit of tier) {
    assert.throws(() => desktop.restore(source.replace(edit.after, edit.before), profile), /Unsupported/);
  }
  for (const supported of [true, false]) {
    const expected = await automationRequests(input, supported);
    const [thread, cron, heartbeat] = expected;
    assert.equal(thread.serviceTier, null);
    assert.equal(cron.serviceTier, null);
    assert.equal(heartbeat.turnTrigger, 'automation_heartbeat_scheduled');
    if (supported) assert.equal(heartbeat.serviceTierForTurn, 'default');
    else assert.equal(heartbeat.serviceTier, null);
    for (const params of expected) {
      delete params.serviceTier;
      delete params.serviceTierForTurn;
    }
    for (const host of [source, targeted]) {
      assert.deepEqual(await automationRequests(host, supported), expected);
    }
  }
}

function checkSharedHost(target) {
  for (const value of [target.input, target.source]) {
    const result = heartbeat.transform(value);
    assert.equal(result.status, 'already-open-native');
    assert.equal(result.source, value);
    assert.throws(() => heartbeat.transform(value + '\n// drift'), /Unsupported/);
  }
  const host = target.source;
  assert(host.includes('eKJ().warning("Failed to reload crashed window"'));
  const start = host.indexOf('installWebContentsDiagnostics(e,t){');
  const end = host.indexOf('maybeRecoverFromRendererCrash(e,t){', start);
  assert(start >= 0 && end > start);
  for (const [reason, quitting, logged, fatal] of [['crashed', false, 1, 1], ['oom', false, 1, 1],
    ['killed', false, 1, 0], ['clean-exit', false, 0, 0], ['crashed', true, 0, 0]]) {
    const logs = [], fatals = [], messages = [], contents = new EventEmitter();
    contents.id = 2;
    const manager = evaluate('({' + host.slice(start, end) + '})', {
      eKJ: () => ({warning: (...args) => logs.push(args)}), pO: value => value, eSr: value => value, ev5: () => ({})});
    Object.assign(manager, {options: {errorReporter: {reportFatal: value => fatals.push(value)}},
      appQuitting: quitting, appBadgeCounts: new Map(), rendererRecoveryAttempts: new Set(),
      readyWebContentsIds: new Set([2]), maybeRecoverFromRendererCrash: () => true,
      isPageWindow: () => false, sendMessageToWebContents: (_, value) => messages.push(value)});
    manager.installWebContentsDiagnostics({id: 1, webContents: contents, isDestroyed: () => true}, 'primary');
    contents.emit('render-process-gone', {}, {reason, exitCode: 3});
    assert.equal(logs.length, logged); assert.equal(fatals.length, fatal); assert.equal(messages.length, fatal);
    if (logged) {
      assert.equal(logs[0][1].safe.windowId, 1);
      assert.equal(logs[0][1].safe.webContentsId, 2);
    }
  }
}

async function main() {
  for (const target of plan.targets) {
    const profile = layout.files.find(p => p.file === target.file);
    if (plan.version === '26.1218.14179.0' && target.kinds.includes('startup-renderer-diagnostics')) {
      await checkAutomationTiers(target, profile);
    }
    const scratch = fs.mkdtempSync(path.join(os.tmpdir(), 'desktop-syntax-'));
    const file = path.join(scratch, 'check.mjs');
    try {
      fs.writeFileSync(file, target.source, {flag: 'wx'});
      const syntax = spawnSync(process.execPath, ['--check', file], {encoding: 'utf8', windowsHide: true});
      assert.equal(syntax.status, 0, target.file + ': ' + syntax.stderr?.slice(-1200));
    } finally {
      fs.rmSync(file, {force: true});
      fs.rmdirSync(scratch);
    }
    assert.equal(desktop.transform(target.source, profile, models).status, 'already-patched');
    assert.equal(desktop.transform(target.source, profile, models, 'model-experience').source, target.source);
    assert.throws(() => desktop.transform(target.input + '\n// drift', profile, models), /Unsupported/);
    if (target.kinds.includes('proxy-env')) {
      assert(profile.proxyOnly, 'Missing pinned proxy-only bootstrap');
      const proxy = patchSource(target.input);
      assert.equal(proxy.status, 'patched');
      assert.equal(desktop.restore(proxy.source, profile), target.input);
      assert.equal(desktop.transform(proxy.source, profile, models).source, target.source);
      assert.throws(() => desktop.restore(proxy.source + '\n// drift', profile), /Unsupported/);
    }
    for (const {kind, before, after} of profile.edits) {
      if (kind === 'fast-request') await checkRequest(target.input.replace(before, after));
      if (kind === 'fast-ui') checkUi(target.source);
      if (kind === 'startup-renderer-diagnostics') checkSharedHost(target);
      if (kind === 'ultra' || kind === 'ultra-host') {
        for (const custom of [false, true]) for (const gate of [false, true]) {
          const context = {i: true, O: custom, w: {}, c: () => gate, nL: {i: () => gate},
            tQ: {c: () => custom}, t: {}, m: {}};
          assert.equal(evaluate('({' + after + '})', context).includeUltraReasoningEffort, custom || gate);
        }
      }
      if (['browser-in-app', 'browser-external', 'computer-use'].includes(kind)) {
        for (const [enabled, pending, allowed, expected] of [[false, false, true, 'disabled'],
          [true, true, false, 'loading'], [true, false, false, 'config-requirement-disabled'],
          [true, false, true, 'available']]) {
          const contexts = {
            'browser-in-app': {b: enabled, R: pending, N: allowed, M: false},
            'browser-external': {v: enabled, A: pending, S: allowed, O: false},
            'computer-use': {C: enabled, L: pending, T: false, U: allowed, w: 'windows'},
          };
          assert.equal(evaluate(after, contexts[kind]), expected);
        }
      }
    }
  }
  const projectCheck = project.patchFiles(root, path.join(os.tmpdir(), 'unused-backup'), true);
  assert.equal(projectCheck.length, 3);
  assert(projectCheck.every(entry => entry.status === 'patched'));
  const replay = await require('./test-desktop-fast-replay.cjs').checkReplay(plan, layout, root, models);
  const localFast = await require('./test-desktop-local-fast.cjs').checkLocalGates(layout.version, root);
  console.log(JSON.stringify({version: plan.version, replay, localFast, files: plan.targets.length, native: plan.native.length,
    fastRequest: count('fast-request'), fastUi: count('fast-ui'), sharedHost: true, projectTargets: projectCheck.length}));
}
main().catch(error => { console.error(error.stack?.slice(-1600) ?? error.message); process.exitCode = 1; });
