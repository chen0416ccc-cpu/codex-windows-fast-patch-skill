'use strict';
const fs = require('node:fs');
const path = require('node:path');
const vm = require('node:vm');
const assert = require('node:assert/strict');
const {spawnSync} = require('node:child_process');
const crypto = require('node:crypto');
const {transform, resolveManifest} = require('./patch-desktop-261029.cjs');
const root = process.argv[2];
const manifest = resolveManifest(rel => fs.existsSync(path.join(root, rel)));
assert(['26.1103.3517.0', '26.1103.4239.0', '26.1103.7773.0', '26.1106.6628.0', '26.1123.12889.0', '26.1123.13983.0', '26.1201.5006.0'].includes(manifest.version));
const december01 = manifest.version === '26.1201.5006.0';
const november23 = ['26.1123.12889.0', '26.1123.13983.0'].includes(manifest.version);
const splitLayout = november23 || december01;
const latest = splitLayout || manifest.version === '26.1106.6628.0';
let checks = 0;
const models = ['fixture-model'];
async function main() {
  assert.equal(manifest.files.length, december01 ? 23 : november23 ? 34 : latest ? 33 : 29);
  assert.throws(()=>resolveManifest(()=>false),/Expected one complete/);
  assert.throws(()=>resolveManifest(rel=>rel!==manifest.files[0].file&&fs.existsSync(path.join(root,rel))),/Expected one complete/);
  checks+=3;
  for (const profile of manifest.files) {
    const source = fs.readFileSync(path.join(root, profile.file), 'utf8');
    const patched = transform(source, profile, models);
    const syntax=spawnSync(process.execPath,['--check','--input-type=module'],{input:patched.source,encoding:'utf8',windowsHide:true});
    assert.equal(syntax.status,0,syntax.stderr?.slice(-1000));
    assert.equal(transform(patched.source, profile, models).status, 'already-patched');
    assert.throws(() => transform(source + 'drift', profile, models), /Unsupported/);
    assert.equal(transform(patched.source, profile, models, 'model-experience').source, patched.source);
    checks += 4;
    if (profile.edits.length > 1) {
      // Model-only is an accepted complete state; use an unrelated or startup
      // edit when checking rejection of an incomplete desktop patch.
      const e = profile.edits.find(edit=>edit.kind.startsWith('startup-')) ??
        profile.edits.find(edit=>!['custom-models','fast-request','fast-ui','ultra','ultra-host'].includes(edit.kind)) ?? profile.edits[0];
      const partial = source.replace(e.before, e.after.replace('__MODELS_JSON__', JSON.stringify(models)));
      assert.throws(() => transform(partial, profile, models), /Unsupported/, profile.file); checks++;
    }
    for (const edit of profile.edits) {
      if (edit.kind === 'ultra') {
        const [,, enabled, get, ns] = edit.before.match(/(\w+)=(\w+)&&(\w+)\((\w+)\.JW,/);
        const custom = edit.after.match(/&&\((\w+)\|\|/)[1];
        const context = {[enabled]:true, [custom]:true, [get]:()=>false, [ns]:{JW:{}}};
        assert.equal(vm.runInNewContext(edit.after, context), true);
        context[custom] = false;
        assert.equal(vm.runInNewContext(edit.after, context), false);
        context[enabled] = false; context[custom] = true;
        assert.equal(vm.runInNewContext(edit.after, context), false); checks += 3;
      }
      if (edit.kind === 'ultra-host') {
        const [, customNs, customArg, gateNs] = edit.after.match(/\(0,(\w+)\.cc\)\((\w+)\)\|\|\(0,(\w+)\.ie\)/);
        for (const [custom, gate, expected] of [[true,false,true],[false,false,false],[false,true,true]]) {
          const context = {[customNs]:{cc:()=>custom},[gateNs]:{ie:()=>gate},[customArg]:'fixture-provider',t:{}};
          const result = vm.runInNewContext('({' + edit.after + '})', context);
          assert.equal(result.includeUltraReasoningEffort, expected); checks++;
        }
      }
      if (edit.kind === 'fast-request') {
        const index = source.indexOf(edit.before);
        const start = source.lastIndexOf('async function(', index);
        const end = december01 ? source.indexOf('}})', index) + 1 : source.indexOf(')}(', index) + 2;
        assert(start >= 0 && end > index && end - start < 800);
        const before = source.slice(start, end);
        const after = before.replace(edit.before, edit.after);
        const authNs = before.match(/await \(0,(\w+)\.s\)/)[1];
        const requirements = before.match(/await \(0,(\w+)\.Wr\)/)[1];
        const converter = before.match(/\(0,(\w+)\.W6\)/)[1];
        for (const method of ['apikey','chatgpt','amazonBedrock','personalAccessToken']) {
          let calls = 0, caches = 0;
          const context = {[authNs]:{s:async()=>method},[requirements]:{Wr:async()=>{calls++;return ['priority'];},b9:'key'},[converter]:{W6:value=>value}};
          const fn = vm.runInNewContext('(' + after + ')',context);
          const result = await fn({query:{setData(){caches++;}}},'local');
          assert.equal(calls,1); assert.equal(caches,1); assert.deepEqual(Array.from(result),['priority']); checks+=3;
          if (method==='apikey') {
            calls=0;
            assert.equal(await vm.runInNewContext('('+before+')',context)({query:{setData(){}}},'local'),null);
            assert.equal(calls,0);checks+=2;
          }
        }
      }
      if (edit.kind === 'custom-models') {
        const context={s:{model:'fixture-model',hidden:true},e:null,i:false,o:false,a:true,n:'apikey',r:new Set(),t:false,l:undefined};
        assert.equal(vm.runInNewContext(edit.after.replace('__MODELS_JSON__',JSON.stringify(models)),context),true);
        context.s.model='unknown';
        assert.equal(vm.runInNewContext(edit.after.replace('__MODELS_JSON__',JSON.stringify(models)),context),false);checks+=2;
      }
      if (edit.kind === 'startup-renderer-diagnostics') {
        for (const [reason,quitting,expected] of [['crashed',false,1],['oom',false,1],['killed',false,1],['clean-exit',false,0],['crashed',true,0]]) {
          const records=[];
          const emitter = edit.before.match(/^(\w+)\.on\(/)[1];
          const logger = edit.after.match(/(\w+)\(\)\.warning\(/)[1];
          const context={e:{},n:1,i:2,r:3,t:'primary',[emitter]:{on:(_,cb)=>{context.callback=cb;}},[logger]:()=>({warning:(name,entry)=>records.push({name,...entry})})};
          vm.runInNewContext('(function(){'+edit.after+';})}).call({isAppQuitting:'+quitting+',appBadgeCounts:{delete(){}}})',context);
          context.callback(null,{reason,exitCode:3});
          assert.equal(records.length,expected);
          if(expected){assert.equal(records[0].safe.reason,reason);assert.equal(Object.keys(records[0].sensitive).length,0);}
          checks++;
        }
      }
    }
  }
  const shared=manifest.files.find(p=>p.edits.some(e=>e.kind==='startup-bootstrap-budget'));
  const source=fs.readFileSync(path.join(root,shared.file),'utf8');
  const deadline=shared.edits.find(e=>e.kind==='startup-bootstrap-budget');
  const at=source.indexOf(deadline.before);
  const begin=source.lastIndexOf(splitLayout ? 'async function(e,t,n){' : 'async function(e,t){',at);
  const end=source.indexOf(december01 ? '}(e,H,()=>' : november23 ? '}(e,G,()=>' : '}(e,k);try{',at)+1;
  assert(begin>=0&&end>at);
  const fn=source.slice(begin,end).replace(deadline.before,deadline.after);
  const failure = fn.match(/new (\w+)\(c\.CodexPostLoginStatsigBootstrapFailureType/)[1];
  const request = fn.match(/await (\w+)\.CodexRequest\.postResponse/)[1];
  const brand = fn.match(/brand_name:(\w+)\.C\.toLowerCase/)[1];
  for(const [platform,expected] of [['Windows',5000],['macOS',62500]]){
    const timers=[];
    const context={AbortController,AbortSignal,setTimeout:(cb,ms)=>{timers.push({cb,ms});return timers.length;},clearTimeout(){},Error,
      c:{CodexPostLoginStatsigBootstrapFailureType:{CODEX_POST_LOGIN_STATSIG_BOOTSTRAP_FAILURE_TYPE_REQUEST_FAILED:1}},
      [failure]:class extends Error{constructor(type,cause){super(cause.message);this.cause=cause;this.failureType=type;}},
      E:{_qC:(promise,signal)=>Promise.race([promise,new Promise((_,reject)=>signal.addEventListener('abort',()=>reject(signal.reason),{once:true}))])},
      [request]:{CodexRequest:{postResponse:()=>new Promise(()=>{})}},[brand]:{C:'Codex'}};
    const pending=vm.runInNewContext('('+fn+')',context)({systemName:platform},{current:0});
    assert.equal(timers[0].ms,expected);
    timers[0].cb();
    await assert.rejects(pending,/deadline/);checks+=2;
  }
  for(const profile of manifest.native){
    const source=fs.readFileSync(path.join(root,profile.file),'utf8');
    assert.equal(crypto.createHash('sha256').update(source).digest('hex'),profile.sha256);
    for(const witness of profile.witnesses)assert(source.includes(witness));
    checks++;
  }
  const edits = manifest.files.flatMap(profile=>profile.edits);
  const expectedCounts = december01
    ? [['fast-request',5],['fast-ui',8],['ultra',7],['ultra-host',1]]
    : [['fast-request',november23?10:latest?8:7],['fast-ui',november23?9:7],['ultra',november23?12:latest?14:11],['ultra-host',latest?1:0]];
  for (const [kind, expected] of expectedCounts) {
    assert.equal(edits.filter(edit=>edit.kind===kind).length,expected); checks++;
  }
  console.log(JSON.stringify({checks,version:manifest.version,files:manifest.files.length,native:manifest.native.length,
    fastRequests:edits.filter(edit=>edit.kind==='fast-request').length,fastUi:edits.filter(edit=>edit.kind==='fast-ui').length,ultra:edits.filter(edit=>edit.kind==='ultra').length,ultraHost:latest?1:0}));
}
main().catch(error=>{console.error(error.stack?.slice(-1500)??error.message);process.exitCode=1;});
