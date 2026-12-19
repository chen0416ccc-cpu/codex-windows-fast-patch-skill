'use strict';

const fs = require('node:fs');
const path = require('node:path');
const assert = require('node:assert/strict');
const {readHeader, repack, repackAll, rebuildAsar} = require('./repack-project-archive-asar.cjs');
const {selectProfiles, relativePath, transform} = require('./patch-project-archive-state.cjs');

function extractWebview(archive, root) {
  const fd = fs.openSync(archive, 'r');
  try {
    const {header, files, dataStart} = readHeader(fd);
    assert.deepEqual(Object.keys(header.files), ['webview'], 'Unsupported split webview archive');
    assert(!fs.existsSync(path.join(root, 'webview')), 'Split archive collides with app contents');
    for (const [rel, entry] of files) {
      assert(rel.startsWith('webview/') && !rel.split('/').includes('..') && !rel.includes('\\'));
      assert(!entry.unpacked && entry.link === undefined, 'Unsupported split webview entry');
      const target = path.join(root, rel);
      const bytes = Buffer.alloc(entry.size);
      assert.equal(fs.readSync(fd, bytes, 0, bytes.length, dataStart + Number(entry.offset)), bytes.length);
      fs.mkdirSync(path.dirname(target), {recursive: true});
      fs.writeFileSync(target, bytes, {flag: 'wx'});
    }
    return {files: files.size};
  } finally { fs.closeSync(fd); }
}

function repackDesktop(archive, root, output, projectOnly = false) {
  const webview = path.join(path.dirname(archive), 'webview.asar');
  if (!fs.existsSync(webview)) return {app: (projectOnly ? repack : repackAll)(archive, root, output)};
  const projectFiles = projectOnly ? new Map(selectProfiles(rel => fs.existsSync(path.join(root, rel)))
    .map(profile => [relativePath(profile), profile])) : null;
  const specs = [
    {name:'app', original:archive, output},
    {name:'webview', original:webview, output:path.join(path.dirname(output),'webview.asar')}
  ];
  const all = new Set(), extracted = new Set();
  for (const spec of specs) {
    const fd=fs.openSync(spec.original,'r');
    try {
      const {header,files,dataStart}=readHeader(fd);
      if(spec.name==='webview') assert.deepEqual(Object.keys(header.files),['webview']);
      spec.changes=new Map();
      for(const [rel,entry] of files) {
        assert(!all.has(rel),'Archives overlap'); all.add(rel);
        const target=path.join(root,rel);
        if(entry.link!==undefined) {
          assert.equal(fs.realpathSync(target),fs.realpathSync(path.join(root,entry.link)));continue;
        }
        const bytes=fs.readFileSync(target);
        if(entry.unpacked) {
          assert(bytes.equals(fs.readFileSync(path.join(spec.original+'.unpacked',rel))),'Unpacked file differs');continue;
        }
        const original=Buffer.alloc(entry.size);
        assert.equal(fs.readSync(fd,original,0,original.length,dataStart+Number(entry.offset)),original.length);
        if (projectOnly) {
          const profile = projectFiles.get(rel);
          const expected = profile ? Buffer.from(transform(original.toString('utf8'), profile).source) : original;
          assert(bytes.equals(expected), 'Project-only extract differs from pinned transform');
        }
        if(!bytes.equals(original)) spec.changes.set(rel,bytes);
      }
    } finally {fs.closeSync(fd);}
  }
  function walk(dir,prefix='') {
    for(const item of fs.readdirSync(dir,{withFileTypes:true})) {
      const rel=prefix+item.name;
      if(item.isDirectory()) walk(path.join(dir,item.name),rel+'/');else extracted.add(rel);
    }
  }
  walk(root);
  assert(extracted.size===all.size&&[...all].every(rel=>extracted.has(rel)),'Extracted split file set differs');
  return Object.fromEntries(specs.map(spec=>[spec.name,rebuildAsar(spec.original,spec.changes,spec.output)]));
}

module.exports = {extractWebview, repackDesktop};
if (require.main === module) {
  const [mode, archive, root, output] = process.argv.slice(2);
  assert(archive && root && (mode === 'extract' || ['repack', 'repack-project'].includes(mode) && output));
  console.log(JSON.stringify(mode === 'extract' ? extractWebview(archive, root) : repackDesktop(archive, root, output, mode === 'repack-project')));
}
