'use strict';

const assert = require('node:assert/strict');
const vm = require('node:vm');

// Only unpack modules from complete hash-checked bundles. Supply the renderer's
// dependencies in memory; no UI interaction, account writes or network requests.
function moduleFactory(source, id) {
  const at = source.search(new RegExp('[,{]' + id + '(?=\\(|:)'));
  assert(at >= 0, 'Missing Desktop module ' + id);
  const text = source.slice(at + 1, at + 8000).split(/,(?=(?:["'][^"']{4}["']|[\w$]{4})(?:\(\w,\w,\w\)\{|:\(function\(\w,\w,\w\)\{))/)[0];
  const code = text.startsWith(id + ':(') ? text.slice(id.length + 1) : 'function' + text.slice(id.length);
  const factory = vm.runInNewContext('(' + code + ')', {}, {timeout: 1000});
  return (deps = {}) => {
    const out = {}, get = key => deps[key] ?? {};
    get.d = (target, refs, exports) => {
      Object.assign(target, exports);
      for (const [key, getter] of Object.entries(refs)) Object.defineProperty(target, key, {get: getter});
    };
    factory({}, out, get);
    return out;
  };
}

module.exports = {moduleFactory};
