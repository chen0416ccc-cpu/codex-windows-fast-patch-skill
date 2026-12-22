'use strict';

// Targeted build only. Preflight every changed module before writing either ASAR.
const fs = require('node:fs');
const path = require('node:path');
const assert = require('node:assert/strict');
const crypto = require('node:crypto');
const { spawnSync } = require('node:child_process');
const { readHeader, rebuildAsar } = require('./repack-project-archive-asar.cjs');
const { createProviderRouter } = require('./provider-routing-runtime.cjs');
const { routingRequest, createRoutingView } = require('./provider-routing-ui.cjs');
const { verifySelection, refreshProviders, createProviderFooter } = require('./provider-routing-menu.cjs');
const { createThreadMenu } = require('./provider-routing-thread-menu.cjs');
const { createSideMenu } = require('./provider-routing-side-menu.cjs');
const hash = bytes => crypto.createHash('sha256').update(bytes).digest('hex');
const code = fn => '(' + fn.toString().replace(/\r\n/g, '\n') + ')';
const view = code(createRoutingView) + '(' + code(routingRequest) + ')';
const swapIcon = '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 20 20" fill="none" stroke="currentColor" stroke-width="1.55" stroke-linecap="round" stroke-linejoin="round"><path d="M3 6.5h14m-3.5-3.5L17 6.5 13.5 10M17 13.5H3M6.5 10 3 13.5 6.5 17"/></svg>';
const settings = 'function ej(e){let t,s,l,x,j,v,_,C,S,A,N,E,L,q,D,W,F,G,B=(0,n.c)(97)';
const menu = 'null!=e_&&ee.push(e_);let eL=function(e,{isOrbit:t,isArchived:n})';
const bridge = 'this.clientRequestQueue=new u6({prepareDesktopRequest:this.options.prepareDesktopRequest,prepareRequest:e=>';
const internal = 'let n=this.options.prepareDesktopRequest?.(e,!1);';
const response = 'deliverResponse(e,t){var r,n;let i=Date.now(),s=uV(e.id);';
const choose = 'await O.W(H,U,[{keyPath:"model_provider",value:e,mergeStrategy:"replace"}],f.Q(eC.layers))';
const footer = 'function t4(e){let t,n,r,o,s,i,c,u,d,p,h,m,x,w,y,v,I,b,k,A,C,j=(0,l.c)(84)';
function sideProfile(file, digest, v7, v8, loader, mapping) {
  const anchor = loader + '.d(t,{},{getSideChatContextMenuItems:function(e,t,' + loader + ')';
  return { version: 'v10', v8, v7, archive: 'webview.asar', file: 'webview/assets/async/' + file, digest, edits: [
    [anchor, 'const cwfpSide=' + code(createSideMenu) + '(' + loader + ',' + code(createThreadMenu) +
      ',' + code(routingRequest) + ',' + JSON.stringify(swapIcon) + ');' + anchor],
    [mapping, 'cwfpSide(e,t,' + mapping + ')']
  ] };
}
const profiles = [
  {
    version: 'v10', v8: '6dfbef5a3d4ede258904fbe7180d3145eda305b37ffd5c66fed8fdce9257c5dc',
    v7: 'e580cc19c0189f996c1fbfba2c8c8d30983d82e8d9537eb1a11e9acd6c8c866b',
    v6: 'e4dd12f4d145494731e0279b5b2caeeccf91a56c2c8ab6ee10d28f317b1d42be',
    v3: 'd24522b6939e243a175e8458ae24de30670b1e97f041da52b7e42374d2511a0d',
    v2: 'aea5dc1880737f05476f3cb97bb889587fa7ed3fbfee03e3d68623bca12e0e7a',
    legacy: '64006e284aef785281977491c3c61f479e7d05426c29fff60d210d1bca2b2ba8',
    archive: 'app.asar', file: '.vite/build/app-server-host.js', digest: '6914b5e2925dc216a7c27107c539e025217f12467625d840fd693fdd8b103324',
    edits: [
      [bridge, 'this.cwfpRouting=' + code(createProviderRouter) + '(this);' +
        'this.clientRequestQueue=new u6({prepareDesktopRequest:(e,t)=>{const native=this.options.prepareDesktopRequest?.(e,t);' +
        'if(!this.cwfpRouting.interested(e))return native;const alive=this.captureRequestLifetime();' +
        'return Promise.resolve(native??e).then(req=>(alive(),this.cwfpRouting.prepare(req))).then(req=>(alive(),req))},prepareRequest:e=>'],
      [internal, internal + 'if(!t?.cwfpRoutingInternal&&this.cwfpRouting.interested(e)){const alive=this.captureRequestLifetime();' +
        'return Promise.resolve(n??e).then(req=>(alive(),this.cwfpRouting.prepare(req))).then(req=>(alive(),this.dispatchInternalRequest(req,t)))}'],
      [response, response + 'e=this.cwfpRouting.decorate(e);']
    ]
  },
  {
    version: 'v10', v8: 'd751a9785b1a489682b50924c2f8b756553dd815dba5696de36f22328f5b673e',
    v7: '5892c19695c33797a8f1280d260d4dac60dcb8119df9fe021165cf7fc78052bd',
    v4: '75786283e444afafb75d20a36508ccc9597e55cc3b0910a965e9e0311f44a30a',
    priorEdits: 2, v2: 'f2ce92e9dd427b98f197c44a03ccd4a93e4bdfe7fe752e9aaaa002b8fb2e2a53',
    legacy: 'ecbd3ae700e0f549d3b31c006c4ea477b8d19bde7bfde38a6b3115d3a7dadd5d',
    archive: 'webview.asar', file: 'webview/assets/async/269965.804e27143d.js', digest: 'aac3c7523ecdf83f65c94fc64d7271bbf69b9ebae36cc6b10264ed93cc615f99',
    edits: [
      [settings, 'const cwfpSettings=' + view + ',cwfpVerify=' + code(verifySelection) +
        ',cwfpRefresh=' + code(refreshProviders) + ',cwfpRequest=' + code(routingRequest) + ';' +
        'function CwfpControls(props){return cwfpSettings.policyPanel(props,c)}' +
        'function CwfpPolicy(props){const [revision,change]=c.useState(0);c.useEffect(()=>{' +
        'const update=()=>change(n=>n+1);window.addEventListener("cwfp-provider-state-change",update);' +
        'return()=>window.removeEventListener("cwfp-provider-state-change",update)},[]);' +
        'return (0,a.jsx)(CwfpControls,props,revision)}' + settings],
      ['onRestart:E,onTest:L,children:[D,W,F]', 'onRestart:E,onTest:L,children:[U===w.f?(0,a.jsx)(CwfpPolicy,' +
        '{client:H.get(T.u,U),managed:eA||es,selected:eu,restart:ey,gateways:x,refresh:()=>cwfpRefresh(X,U)}):null,D,W,F]'],
      // Read the current state inside the memoized callback, without
      // capturing a stale restart flag from a previous settings render.
      [choose, 'const cwfpInitial=U===w.f?H.get(T.u,U):null,cwfpPending=!cwfpInitial||H.get(ex,U)||H.get(eh,U)!==eu;' + choose +
        ';await cwfpVerify({scope:H,host:U,local:w.f,clientKey:T.u,initialClient:cwfpInitial,originalKey:eh,editKey:ex,previous:eu,' +
        'target:e,before:e_,pending:cwfpPending,readGateways:O.Q,request:cwfpRequest,refresh:cwfpRefresh})']
    ]
  },
  {
    version: 'v10', v8: '2f07caa2f9d0c00ca3590f249a34411385c357fc2cab7d8ad988c79ef4c1dc58',
    v7: '150e0257f69b315ec232b9e402c62b5c4771e7bf765bfb17a00a813bb1403618',
    v6: '4a9e32bea83f6dbfd200a088b3519c01a3b03ead7370d6797136e02e23202992',
    v5: '206ece9f451258317dd3395de533623182d47bdfbc50bc5fb7aa1f2e2cde6e94',
    priorEdits: 2, v2: 'bc15f85625da44fa273ced7b98d71c62da29ceba75c483d0c9ed65bdcd4ab528',
    legacy: 'd71e45d5497df343f0c0a17328750f9f54bb9ab19f3400d6cc49142b07b6a848',
    archive: 'webview.asar', file: 'webview/assets/async/986603.48d0b8c64c.js', digest: '20a00b4fdf155da9cb624d66b717ad1ae73be06f972f2541034260d24bc11040',
    edits: [
      ['eC=n("kB0c");let ej=', 'eC=n("kB0c");const cwfpRpc=(scope,host)=>scope.get(n("l00C").u,host)?.rpc,' +
        'cwfpDanger=(scope,text)=>scope.get(n("SGsN").I).danger(text),cwfpMenu=' + code(createThreadMenu) +
        '(n("PsLZ"),' + code(routingRequest) + '),cwfpSwap=ep.Y(' + JSON.stringify(swapIcon) + ');let ej='],
      [menu, 'null!=e_&&ee.push(e_);if(C===Z.f&&!j&&!O&&!t.isArchived&&!t.isTeamTaskThread&&t.parentConversationId==null&&' +
        '"shared"!==e.historyAccess&&"enabled"===t.historyActions&&("sidebar"===o||D))ee.push({id:"cwfp-provider",icon:cwfpSwap,' +
        'message:l.z({id:"cwfp.thread.provider",defaultMessage:"会话提供商"}),' +
        'submenu:cwfpMenu.submenu({getRpc:()=>cwfpRpc(r,C),threadId:b,notify:text=>cwfpDanger(r,text)},t.cwfpNative)});' +
        'let eL=function(e,{isOrbit:t,isArchived:n})'],
      [',y=[];if("sidebar"===o&&e.isSearch)', ',y=[];if("sidebar"===o&&!e.isRowMenu&&l===Z.f&&!p.isOrbit&&!p.isArchived&&' +
        '!p.isLegacyWsl&&!p.isTeamTaskThread&&p.parentConversationId==null&&"shared"!==e.historyAccess&&' +
        'window.showNativeContextMenu&&document.documentElement.dataset.codexWindowChrome!=="application-menu")' +
        'y.push(cwfpMenu.native(()=>cwfpRpc(t,l),a).then(s=>{p.cwfpNative=s}));if("sidebar"===o&&e.isSearch)']
    ]
  },
  {
    version: 'v10', v8: '1e8f12c1e490a1e06200a354996c0e8b9232e5a096f3d83a7c03c4c144713e2c',
    v7: '887cff142466778c9cf9b202e864f25f40de98f5d745b1d03045c6dc02029cac',
    v4: '45645d4168fdc87d8b7c17730887181aec16a7edf9fe5493717ec03d09b58f2a',
    archive: 'webview.asar', file: 'webview/assets/async/903943.a91282598b.js',
    digest: '83e49947f88e1a537e6e79202657736ecedb4c18562e9e9c80b159fd304c2a1a',
    edits: [
      [footer, 'const CwfpRows=' + code(createProviderFooter) + '(w,L.m,L.t,' + code(routingRequest) +
        ',' + code(refreshProviders) + ');function CwfpFooter(){const scope=g.g(ex.u),host=ts.f,' +
        'client=g._(n("l00C").u,host);return (0,a.jsx)(CwfpRows,{client,host,cache:scope.queryClient,' +
        'notify:message=>scope.get(q.I).danger(message)})}' + footer],
      ['usageItems:k,workspaceInviteItem:aW',
        'usageItems:null!=tA&&tT?(0,a.jsxs)(a.Fragment,{children:[(0,a.jsx)(CwfpFooter,{}),k]}):k,workspaceInviteItem:aW']
    ]
  },
  sideProfile('601050.ff5a91bab5.js', 'f0fad089082a120aba6fd5e0982513611500f83a3a92fb95dc378d1d0ad8c323',
    '42016b4f2bf52eee1690dc2d232d9fda7a08d01e8b303cd4b81fe0041d368a2e',
    'be1d47404acd1917389ec10ca0377d8b23fb053bb98233a16cd99d4de3f33037', 'a', 'l.map(e=>({...d.d(void 0,e),beforePin:e.beforePin}))'),
  sideProfile('955083.29c461c0fb.js', 'dfa2700fa5f1fa3358e19119384b0a76f13c4696117f310d36f48a0db332b682',
    '81f6405cd18fb0e76c61cb7cbeeaed13fa3444528cb9bb1342a7e27786553d8e',
    '4b4c7fdaf025ffdeb10fd7c19a1a3c08a0756d5c7e9a4a72e29a5b12d8f4e4ee', 'n', 'i.map(e=>({...o.d(void 0,e),beforePin:e.beforePin}))')
];
function once(source, needle, replacement) {
  const first = source.indexOf(needle);
  assert(first >= 0 && first === source.lastIndexOf(needle), 'Missing or ambiguous provider routing anchor');
  return source.slice(0, first) + replacement + source.slice(first + needle.length);
}
function transform(profile, bytes) {
  const original = bytes.toString('utf8');
  // Each module has its own history. The settings and footer stayed at v4 until v7.
  const version = profile.version;
  const edits = profile.edits.map(([old, value], index) =>
    [old, '/*cwfp-routing-' + version + '-' + index + '*/' + value + '/*cwfp-end-' + index + '*/']);
  const digest = hash(bytes);
  const markedCurrent = original.includes('/*cwfp-routing-' + version + '-');
  const markedV9 = version === 'v10' && original.includes('/*cwfp-routing-v9-');
  const legacy = digest === profile.legacy;
  const v2 = digest === profile.v2;
  const prior = legacy ? 'v1' : v2 ? 'v2' : digest === profile.v3 ? 'v3' :
    digest === profile.v4 ? 'v4' : digest === profile.v5 ? 'v5' : digest === profile.v6 ? 'v6' :
    digest === profile.v7 ? 'v7' : digest === profile.v8 ? 'v8' : null;
  const count = legacy || v2 ? profile.priorEdits ?? edits.length : edits.length;
  let source = original;
  let current = false;
  let stale = false;
  if (markedCurrent || markedV9) {
    const markerVersion = markedCurrent ? version : 'v9';
    assert(!(markedCurrent && markedV9), 'Mixed provider routing marker versions');
    current = true;
    for (const [index, [old, value]] of edits.entries()) {
    // The injected UI is generated from provider-routing-ui.cjs. Its source
    // can change between skill releases while the surrounding ASAR marker
    // stays stable. Remove a prior injection by marker boundaries instead of
    // requiring the current generated function text to match byte for byte.
    // This keeps an already patched Desktop package upgradeable after a UI
    // fix, while the stock digest check below still rejects unrelated edits.
    const start = '/*cwfp-routing-' + markerVersion + '-' + index + '*/';
    const end = '/*cwfp-end-' + index + '*/';
    const from = source.indexOf(start), to = source.indexOf(end, from);
    assert(from >= 0 && to > from, 'Missing current routing boundary');
    const block = source.slice(from, to + end.length);
    if (markerVersion !== version || block !== value) current = false;
    source = once(source, block, old);
    }
    if (!current) stale = true;
  }
  // Only known whole-module digests are eligible. Verify upstream bytes
  // again after unwrapping so third-party edits cannot be discarded.
  if (prior) for (const [index, [old]] of edits.slice(0, count).entries()) {
    const start = '/*cwfp-routing-' + prior + '-' + index + '*/', end = '/*cwfp-end-' + index + '*/';
    const from = source.indexOf(start), to = source.indexOf(end, from);
    assert(from >= 0 && to > from, 'Missing legacy routing boundary');
    source = once(source, source.slice(from, to + end.length), old);
  }
  // Every marked build must restore to the pinned original module before it
  // can be accepted. This rejects changes outside the injected boundaries
  // even when the current patch markers and injected text are intact.
  assert.equal(hash(source), profile.digest, 'Unsupported provider routing build or modified module: ' + profile.file);
  if (current) source = original;
  else for (const [old, value] of edits) source = once(source, old, value);
  const type = profile.archive === 'webview.asar' ? 'module' : 'commonjs';
  const checked = spawnSync(process.execPath, ['--check', '--input-type=' + type], {
    input: source, encoding: 'utf8', windowsHide: true, maxBuffer: 8 * 1024 * 1024
  });
  if (checked.status !== 0) throw Error('Syntax error in ' + profile.file + ': ' + (checked.stderr || checked.error).toString().slice(-900));
  return { bytes: Buffer.from(source), patched: current, stale, legacy, v2, prior };
}
function readEntry(archive, file) {
  const fd = fs.openSync(archive, 'r');
  try {
    const { files, dataStart } = readHeader(fd);
    const entry = files.get(file);
    assert(entry && !entry.unpacked && entry.offset != null && entry.size < 16 * 1024 * 1024, 'Missing or unsupported module: ' + file);
    const buffer = Buffer.alloc(entry.size);
    assert.equal(fs.readSync(fd, buffer, 0, buffer.length, dataStart + Number(entry.offset)), buffer.length);
    if (entry.integrity?.hash) assert.equal(hash(buffer), entry.integrity.hash, 'Module integrity mismatch');
    return buffer;
  } finally {
    fs.closeSync(fd);
  }
}
function classify(plan) {
  if (plan.length !== profiles.length) return null;
  if (plan.every(p => p.patched)) return 'current';
  if (plan.every(p => p.patched || p.stale) && plan.some(p => p.stale)) return 'stale-current';
  const state = plan.map(p => p.patched ? 'current' : p.stale ? 'stale-current' : p.prior || 'stock').join('/');
  // Match the complete set, including both lazy copies of the side-chat menu.
  return ({
    'stock/stock/stock/stock/stock/stock': 'stock',
    'v1/v1/v1/stock/stock/stock': 'v1',
    'v2/v2/v2/stock/stock/stock': 'v2',
    'v3/v2/v2/stock/stock/stock': 'v3',
    'v3/v4/v2/v4/stock/stock': 'v4',
    'v3/v4/v5/v4/stock/stock': 'v5',
    'v6/v4/v6/v4/stock/stock': 'v6',
    'v7/v7/v7/v7/v7/v7': 'v7',
    'v8/v8/v8/v8/v8/v8': 'v8',
    'stale-current/stale-current/stale-current/stale-current/stale-current/stale-current': 'stale-current'
  })[state] ?? null;
}
// The tab strip shares a chunk with the model picker. A reviewed, reversible
// model edit is compatible. Missing, ambiguous or mixed chunks are not.
function routingLayout(app) {
  const desktop = require('./patch-desktop-261029.cjs');
  const webview = path.join(path.dirname(fs.realpathSync(app)), 'webview.asar');
  const fd = fs.openSync(webview, 'r');
  try {
    const {files} = readHeader(fd);
    const candidates = desktop.layouts()
      .map(l => ({version: l.version, model: l.files.find(p => p.edits.some(e => e.kind === 'custom-models'))}))
      .filter(p => files.has(p.model.file));
    assert.equal(candidates.length, 1, 'Review the tab strip using inspect-desktop-compatibility.cjs');
    const [{version, model}] = candidates;
    assert(desktop.routingLayouts.some(r => r.version === version), 'Check the routing modules and tab strip for this layout');
    desktop.restore(readEntry(webview, model.file).toString('utf8'), model);
    return {profile: version, tabs: model.file};
  } finally { fs.closeSync(fd); }
}

function inspect(app) {
  assert.equal(path.basename(app), 'app.asar');
  const root = path.dirname(fs.realpathSync(app));
  const plan = profiles.map(p => ({ ...p, ...transform(p, readEntry(path.join(root, p.archive), p.file)) }));
  const from = classify(plan);
  assert(from, 'Mixed patched and unpatched modules');
  return {...routingLayout(app), from, plan, root};
}

function patch(app, destination, expected) {
  const {root, profile, from, plan} = inspect(app);
  if (expected) assert.equal(profile, expected, 'Package build differs from reviewed routing assets');
  if (from === 'current') return { status: 'already-patched', profile, from };
  fs.mkdirSync(destination, { recursive: true });
  const outputDir = fs.realpathSync(destination);
  assert.notEqual(outputDir.toLowerCase(), root.toLowerCase(), 'Use a separate work directory');
  const archives = [];
  for (const archive of ['app.asar', 'webview.asar']) {
    const output = path.join(outputDir, archive);
    const updates = new Map(plan.filter(p => p.archive === archive && !p.patched).map(p => [p.file, p.bytes]));
    const input = path.join(root, archive);
    let result;
    if (!updates.size) {
      fs.copyFileSync(input, output, fs.constants.COPYFILE_EXCL);
      const fd = fs.openSync(input, 'r');
      try { result = { files: readHeader(fd).files.size, changed: [] }; }
      finally { fs.closeSync(fd); }
    } else result = rebuildAsar(input, updates, output);
    for (const [file, expected] of updates) assert(readEntry(output, file).equals(expected), 'ASAR readback failed');
    archives.push({ archive, files: result.files, changed: result.changed });
  }
  const readback = inspect(path.join(outputDir, 'app.asar'));
  assert(readback.profile === profile && readback.from === 'current', 'Incomplete provider candidate');
  return { status: 'patched', profile, from, archives };
}

module.exports = { profiles, transform, classify, readEntry, inspect, routingLayout, patch };
if (require.main === module) {
  const args = process.argv.slice(2);
  if (args[0] === '--inspect') {
    const {profile, tabs, from, plan} = inspect(args[1]);
    console.log(JSON.stringify({profile, tabs, from, modules: plan.length}));
  } else console.log(JSON.stringify(patch(...args)));
}
