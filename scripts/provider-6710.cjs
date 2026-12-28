'use strict';

const assert = require('node:assert/strict');
const desktop = require('./desktop-2612186710-profiles.json');
const { createThreadMenu } = require('./provider-routing-thread-menu.cjs');
const { createSideMenu } = require('./provider-routing-side-menu.cjs');
const { routingRequest } = require('./provider-routing-ui.cjs');
const { createProviderFooter, refreshProviders } = require('./provider-routing-menu.cjs');
const { code, swapIcon, settingsPrefix, bridgeEdits, markedEdits } = require('./provider-routing-shared.cjs');

const main = desktop.files.find(p => p.edits.some(e => e.kind === 'custom-models'));
const entry = (name, digest, edits) => ({
  version: 'v11', archive: 'webview.asar', file: 'webview/assets/async/' + name, digest, edits
});
const beforeSettings = 'function ej(e){let t,s,l,x,j,v,_,C,S,A,I,T,O,L,D,W,F,B,Y=(0,n.c)(97)';
const manual = 'await P.W(X,G,[{keyPath:"model_provider",value:e,mergeStrategy:"replace"}],f.Q(eC.layers))';
const title = 'null!=eP&&ee.push(eP);let eR=function(e,{isOrbit:t,isArchived:n})';
const row = ',y=[];if("sidebar"===a&&e.isSearch)';
const head = 'eI=n("sWPr"),eE=n("iNmZ");let eC=';
const footer = 'function tR(e){let t,n,a,s,d,D,W,E,H,ee,en,er,ec,eh,ep,ex,ew,ev,ej,ek,eb,eI,eS,eA,eM,eN,eT,ez,eP,eD,eW,eO,eU,eL,eB,eF,eR,eE,eH,eG=(0,o.c)(343)';

const thread = entry(main.file.split('/').pop(), main.sha256, [
  [head, 'eI=n("sWPr"),eE=n("iNmZ");const cwfpRpc=(scope,host)=>scope.get(n("RwRR").u,host)?.rpc,' +
    'cwfpDanger=(scope,text)=>scope.get(n("mQOG").I).danger(text),cwfpMenu=' + code(createThreadMenu) +
    '(n("PsLZ"),' + code(routingRequest) + '),cwfpSwap=eg.Y(' + JSON.stringify(swapIcon) + ');let eC='],
  [title, 'null!=eP&&ee.push(eP);if(E===Q.f&&!C&&!L&&!t.isArchived&&!t.isTeamTaskThread&&t.parentConversationId==null&&' +
    '"shared"!==e.historyAccess&&"enabled"===t.historyActions&&("sidebar"===a||V))ee.push({id:"cwfp-provider",icon:cwfpSwap,' +
    'message:l.z({id:"cwfp.thread.provider",defaultMessage:"会话提供商"}),' +
    'submenu:cwfpMenu.submenu({getRpc:()=>cwfpRpc(r,E),threadId:v,notify:text=>cwfpDanger(r,text)},t.cwfpNative)});' +
    'let eR=function(e,{isOrbit:t,isArchived:n})'],
  [row, ',y=[];if("sidebar"===a&&!e.isRowMenu&&l===Q.f&&!g.isOrbit&&!g.isArchived&&!g.isLegacyWsl&&' +
    '!g.isTeamTaskThread&&g.parentConversationId==null&&"shared"!==e.historyAccess&&' +
    'window.showNativeContextMenu&&document.documentElement.dataset.codexWindowChrome!=="application-menu")' +
    'y.push(cwfpMenu.native(()=>cwfpRpc(t,l),o).then(s=>{g.cwfpNative=s}));if("sidebar"===a&&e.isSearch)']
]);
thread.sharedDesktop = main;

// Both lazy chunks use the same menu. Only the import IDs changed in 6710.
function side(name, digest, loader, mapping) {
  const anchor = loader + '.d(t,{},{getSideChatContextMenuItems:function(e,t,' + loader + ')';
  const adapted = code(createSideMenu)
    .replaceAll("'ISAq'", "'rz5u'").replaceAll("'kfGJ'", "'slS7'")
    .replaceAll("'l00C'", "'RwRR'").replaceAll("'SGsN'", "'mQOG'");
  for (const id of ['rz5u', 'slS7', 'RwRR', 'mQOG', 'PsLZ', 'Wm8S']) {
    assert(adapted.includes("load('" + id + "')"));
  }
  return entry(name, digest, [
    [anchor, 'const cwfpSide=' + adapted + '(' + loader + ',' + code(createThreadMenu) + ',' +
      code(routingRequest) + ',' + JSON.stringify(swapIcon) + ');' + anchor],
    [mapping, 'cwfpSide(e,t,' + mapping + ')']
  ]);
}

const profiles = [
  {
    version: 'v11', archive: 'app.asar', file: '.vite/build/app-server-host.js',
    digest: 'a7ce904ba5147d1241c776073f165bfc954f33fcf59fc9d71ac3bf48b39f5464',
    edits: bridgeEdits('dU', 'dA')
  },
  entry('999019.448739ec49.js', 'e25e43f3abbc8a08d504429d2c84147a50750a3b876cef71b6e3af5e259a6dd5', [
    [beforeSettings, settingsPrefix + beforeSettings],
    ['onRestart:T,onTest:O,children:[D,W,F]', 'onRestart:T,onTest:O,children:[G===w.f?(0,a.jsx)(CwfpPolicy,' +
      '{client:X.get(E.u,G),managed:eA||es,selected:eu,restart:ey,gateways:x,refresh:()=>cwfpRefresh(H,G)}):null,D,W,F]'],
    [manual, 'const cwfpInitial=G===w.f?X.get(E.u,G):null,cwfpPending=!cwfpInitial||X.get(ex,G)||X.get(eh,G)!==eu;' + manual +
      ';await cwfpVerify({scope:X,host:G,local:w.f,clientKey:E.u,initialClient:cwfpInitial,originalKey:eh,editKey:ex,previous:eu,' +
      'target:e,before:e_,pending:cwfpPending,readGateways:P.Q,request:cwfpRequest,refresh:cwfpRefresh})']
  ]),
  thread,
  entry('494065.048ab5df54.js', 'd6f877d1f2ccad1c2ef1b2bc2d60018d1f94ebec795ff639b6ce756e75a4c7c3', [
    [footer, 'const CwfpRows=' + code(createProviderFooter) + '(x,z.m,z.t,' + code(routingRequest) + ',' + code(refreshProviders) + ');' +
      'function CwfpFooter(){const scope=f.g($.u),host=eF.f,client=f._(n("RwRR").u,host);return (0,l.jsx)(CwfpRows,{client,host,cache:scope.queryClient,' +
      'notify:message=>scope.get(O.I).danger(message)})}' + footer],
    ['usageItems:n_,workspaceInviteItem:nv', 'usageItems:null!=eK&&tf?(0,l.jsxs)(l.Fragment,{children:[(0,l.jsx)(CwfpFooter,{}),n_]}):n_,workspaceInviteItem:nv']
  ]),
  side('749312.1afbd1e81b.js', '0a8825ed73fe696603ef4f7f14e4734d94907f73b0bc1bab04065934af9f8276', 'r', 'l.map(e=>({...o.d(void 0,e),beforePin:e.beforePin}))'),
  side('302767.e3213eb01e.js', '8ec12311297f27c50a578b70d4a435163790905f9f699b5574c5db7f3ca4e2fc', 'n', 'i.map(e=>({...s.d(void 0,e),beforePin:e.beforePin}))')
];

// In this build only, the tab strip, Fast UI and ordinary chat menu share a chunk.
// Only invert the exact three generated blocks. The caller also checks the entire original digest.
function unwrap(input) {
  const edits = markedEdits(thread);
  // The preceding release embedded the older menu in this shared chunk.
  // Pin each complete v10 block, including delimiters. Desktop-only repairs
  // must reapply the exact bytes they found and never upgrade just one chunk.
  if (input.includes('/*cwfp-routing-v10-')) {
    const hashes = [
      '37dc132689519f60c6b091c0513e20e5ae492db56de70c51ae8a4d73153d1221',
      '50a241d5f6d9003f59ebd5b638ff777d535771cd2e222169ba595bf6fb39f204',
      'b43a3812ee7e20b0417d9dca90eeb529797d158301e5b5b23a912ac7b2ec4b2a'
    ];
    for (const [i, pair] of edits.entries()) {
      const begin = '/*cwfp-routing-v10-' + i + '*/', end = '/*cwfp-end-' + i + '*/';
      const a = input.indexOf(begin), b = input.indexOf(end, a);
      assert(a >= 0 && b > a, 'Missing shared v10 block');
      pair[1] = input.slice(a, b + end.length);
      assert.equal(require('node:crypto').createHash('sha256').update(pair[1]).digest('hex'), hashes[i],
        'Unrecognized shared v10 routing change');
    }
  }
  let clean = input;
  for (const [before, block] of edits) {
    const i = clean.indexOf(block);
    assert(i >= 0 && i === clean.lastIndexOf(block), 'Unrecognized shared routing change');
    clean = clean.slice(0, i) + before + clean.slice(i + block.length);
  }
  assert(!clean.includes('/*cwfp-routing-'));
  return { clean, edits };
}

module.exports = { profiles, unwrap, version: desktop.version, main };
