'use strict';
const fs=require('node:fs');
const path=require('node:path');
const vm=require('node:vm');
const assert=require('node:assert/strict');
const {selectProfiles,relativePath,transform}=require('./patch-project-archive-state.cjs');
const root=process.argv[2];
const profile=selectProfiles(rel=>fs.existsSync(path.join(root,rel))).find(p=>p.kind==='archive-errors');
const december01=profile.file==='async/410778.9727a09bf1.js';
assert(december01||profile.file==='async/410778.220911459e.js');
const original=fs.readFileSync(path.join(root,relativePath(profile)),'utf8');
const patched=transform(original,profile).source;
let checks=0;
for(const [source,broken] of [[original,true],[patched,false]]) {
  const start=december01
    ?(source.indexOf('ew=a.length>0?')>=0?source.indexOf('ew=a.length>0?'):source.indexOf('ew=eN.length===0&&a.length>0?'))
    :(source.indexOf('eA=a.length>0?')>=0?source.indexOf('eA=a.length>0?'):source.indexOf('eA=eB.length===0&&a.length>0?'));
  const end=source.indexOf(december01?',eE[100]=':',e_[95]=',start);
  assert(start>0&&end>start);
  const expression=source.slice(start,end),retries=[];
  const context=december01
    ?{a:[{source:'device',label:'device failure'},{source:'chatgpt',label:'account failure'}],eN:[],
      eH:[],eZ:value=>retries.push(value),s:{jsx:(type,props,key)=>({type,props,key})},eg:{t:'container'},
      eh:{ic:'row'},$:{$:'button'},w:{A:'text'},N:{p:{retry:{}}}}
    :{a:[{source:'device',label:'device failure'},{source:'chatgpt',label:'account failure'}],eB:[],
      eG:[],eH:value=>retries.push(value),s:{jsx:(type,props,key)=>({type,props,key})},ep:{t:'container'},
      eg:{ic:'row'},O:{$:'button'},k:{A:'text'},P:{p:{retry:{}}}};
  const render=()=>vm.runInNewContext(expression,context);
  const empty=render();assert.equal(empty.props.children.length,2);checks++;
  empty.props.children[0].props.control({'aria-labelledby':'label'}).props.onClick();
  assert.deepEqual(retries,['device']);checks++;
  if(december01){context.eN=[{kind:'local'}];}else{context.eB=[{kind:'local'}];}
  assert.equal(render()!==null,broken);checks++;
  if(december01){context.eN=[];}else{context.eB=[];}
  assert(render());checks++;
  context.a=[];assert.equal(render(),null);checks++;
  assert(source.includes(december01?'eE[103]!==eN.length':'e_[98]!==eB.length'));
  assert(source.includes(december01?'eE[103]=eN.length':'e_[98]=eB.length'));checks+=2;
}
assert.equal(transform(patched,profile).status,'already-patched');
assert.throws(()=>transform(original+'drift',profile),/Unsupported/);checks+=2;
console.log(JSON.stringify({checks,loadedRowsSuppressStaleFailure:true,emptyFailureRetainsRetry:true,shippedMemoTracksRows:true}));
