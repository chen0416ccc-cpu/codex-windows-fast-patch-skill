'use strict';
const fs = require('node:fs');
const path = require('node:path');
const assert = require('node:assert/strict');
const crypto = require('node:crypto');
const {readHeader} = require('./repack-project-archive-asar.cjs');
const {extractWebview, repackDesktop} = require('./split-desktop-asar.cjs');
const [resources, patched, output] = process.argv.slice(2);
assert(resources && patched && output && !fs.existsSync(output));
fs.mkdirSync(output);
let checks=0, changed=0, unchanged=0, unpacked=0;
const digest = value => crypto.createHash('sha256').update(value).digest('hex');
try {
  const report=repackDesktop(path.join(resources,'app.asar'),patched,path.join(output,'app.asar'));
  assert(report.app && report.webview); checks++;
  for(const name of ['app.asar','webview.asar']) {
    const source=path.join(resources,name), rebuilt=path.join(output,name);
    const oldFd=fs.openSync(source,'r'), newFd=fs.openSync(rebuilt,'r');
    try {
      const before=readHeader(oldFd), after=readHeader(newFd);
      assert.deepEqual([...after.files.keys()],[...before.files.keys()]); checks++;
      for(const [rel,entry] of before.files) {
        const next=after.files.get(rel);
        if(entry.unpacked || entry.link!==undefined) {
          assert.deepEqual(next,entry); unpacked++; continue;
        }
        const bytes=Buffer.alloc(next.size), original=Buffer.alloc(entry.size);
        assert.equal(fs.readSync(newFd,bytes,0,bytes.length,after.dataStart+Number(next.offset)),bytes.length);
        assert.equal(fs.readSync(oldFd,original,0,original.length,before.dataStart+Number(entry.offset)),original.length);
        const expected=fs.readFileSync(path.join(patched,rel));
        assert(bytes.equals(expected),rel);
        if(original.equals(expected)) { unchanged++; }
        else { assert.equal(next.integrity.hash,digest(expected)); changed++; }
        checks++;
      }
    } finally {fs.closeSync(oldFd);fs.closeSync(newFd);}
  }
  const extraction=path.join(output,'extract');
  const result=extractWebview(path.join(output,'webview.asar'),extraction);
  assert(result.files>0);checks++;
  assert.throws(()=>extractWebview(path.join(output,'webview.asar'),extraction),/collides/); checks++;
  assert.throws(()=>extractWebview(path.join(output,'app.asar'),path.join(output,'invalid')),/Unsupported split/);checks++;
  // A project-only invocation must reject unrelated full-desktop edits before
  // replacing either previously generated archive.
  const snapshot = ['app.asar','webview.asar'].map(name => fs.readFileSync(path.join(output,name)));
  assert.throws(()=>repackDesktop(path.join(resources,'app.asar'),patched,path.join(output,'app.asar'),true),/Project-only/);checks++;
  for (const [index,name] of ['app.asar','webview.asar'].entries()) {
    assert(fs.readFileSync(path.join(output,name)).equals(snapshot[index]));checks++;
  }
  console.log(JSON.stringify({checks,changed,unchanged,unpacked,splitRoundTrip:true}));
} finally {fs.rmSync(output,{recursive:true,force:true});}
