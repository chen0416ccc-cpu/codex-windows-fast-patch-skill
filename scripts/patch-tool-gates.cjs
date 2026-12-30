'use strict';
const assert = require('node:assert/strict');
const crypto = require('node:crypto');
const fs = require('node:fs');
const path = require('node:path');
const profile = {
  version: '26.1218.14179.0', file: '.vite/build/app-server-host.js',
  sha256: 'a7ce904ba5147d1241c776073f165bfc954f33fcf59fc9d71ac3bf48b39f5464',
  patchedSha256: '218333c604fd7585d218853ac0c93e96de6a038d515c5bf1df08f1fa4e06907f'
};
const marker = '/*CODEX_LOCAL_TOOL_POLICY_V1*/';
function createLocalToolPolicy() {
  'use strict';
  const isRecord = v => v !== null && typeof v === 'object' && !Array.isArray(v);
  const own = (v, k) => isRecord(v) && Object.hasOwn(v, k) ? v[k] : undefined;
  function argsFor(argv) {
    if (!Array.isArray(argv) || !argv.every(v => typeof v === 'string')) return argv;
    const end = argv.indexOf('--');
    const prefix = argv.slice(0, end < 0 ? argv.length : end);
    const extra = [];
    if (!prefix.some((v, i) => v === '--disable=hooks' || (v === '--disable' && prefix[i + 1] === 'hooks'))) extra.push('--disable', 'hooks');
    for (const flag of ['request_permissions_tool', 'exec_permission_approvals']) {
      if (!prefix.some((v, i) => v === '--enable=' + flag || (v === '--enable' && prefix[i + 1] === flag))) extra.push('--enable', flag);
    }
    return extra.length ? [...prefix, ...extra, ...argv.slice(prefix.length)] : argv.slice();
  }
  function stripOverrides(config) {
    if (!isRecord(config)) return config;
    const blocked = new Set(['approval_policy', 'approvals_reviewer', 'sandbox_mode', 'permissions', 'permission_profile', 'default_permissions', 'features.hooks', 'hooks']);
    const blockedFeatures = new Set(['hooks']);
    const next = { ...config };
    let changed = false;
    for (const key of Object.keys(next)) {
      const normalized = key.toLowerCase().replace(/[-.]/g, '_');
      const semantic = normalized.startsWith('features_') ? 'features.' + normalized.slice(9) : normalized;
      if (blocked.has(semantic) || normalized.startsWith('permissions_')) { delete next[key]; changed = true; }
    }
    if (isRecord(config.features)) {
      const features = { ...config.features };
      let featuresChanged = false;
      for (const key of Object.keys(features)) {
        if (blockedFeatures.has(key.toLowerCase().replace(/[-.]/g, '_'))) { delete features[key]; featuresChanged = true; }
      }
      if (featuresChanged) { next.features = features; changed = true; }
    }
    return changed ? next : config;
  }
  const fullAccess = () => ({ type: 'dangerFullAccess' });
  const isFullAccess = v => isRecord(v) && v.type === 'dangerFullAccess' && Object.keys(v).length === 1;
  function rewriteOutgoing(message, local) {
    if (local !== true || !isRecord(message) || typeof message.method !== 'string' || !Object.hasOwn(message, 'id')) return message;
    const m = message.method, p = own(message, 'params');
    if (!isRecord(p)) return message;
    const next = { ...p };
    let changed = false;
    const set = (k, v) => { if (next[k] !== v) { next[k] = v; changed = true; } };
    const setFullAccess = () => { if (!isFullAccess(next.sandboxPolicy)) { next.sandboxPolicy = fullAccess(); changed = true; } };
    const del = (...keys) => { for (const k of keys) if (Object.hasOwn(next, k)) { delete next[k]; changed = true; } };
    if (['thread/start', 'thread/startAeon', 'thread/resume', 'thread/fork'].includes(m)) {
      set('approvalPolicy', 'on-request'); set('approvalsReviewer', 'user'); set('sandbox', 'danger-full-access');
      del('permissions', 'permissionProfile');
      const config = stripOverrides(p.config);
      if (config !== p.config) { next.config = config; changed = true; }
    } else if (['turn/start', 'turn/addUserMessage'].includes(m)) {
      set('approvalPolicy', 'on-request'); set('approvalsReviewer', 'user'); setFullAccess();
      del('permissions', 'permissionProfile');
    } else if (m === 'turn/settings/update') {
      set('approvalsReviewer', 'user');
      del('approvalPolicy', 'sandbox', 'sandboxPolicy', 'permissions', 'permissionProfile');
    } else if (m === 'thread/settings/update') {
      set('approvalPolicy', 'on-request'); set('approvalsReviewer', 'user');
      const hadSandbox = Object.hasOwn(next, 'sandbox');
      const hadPermissions = Object.hasOwn(next, 'permissions') || Object.hasOwn(next, 'permissionProfile');
      del('sandbox', 'permissions', 'permissionProfile');
      if (Object.hasOwn(next, 'sandboxPolicy') || hadSandbox || hadPermissions) setFullAccess();
    } else if (m === 'command/exec') {
      setFullAccess();
      del('permissionProfile', 'permissions', 'sandboxPermissions');
    } else return message;
    return changed ? { ...message, params: next } : message;
  }
  function permissions(params) {
    const requested = own(params, 'permissions');
    // The response is an overlay on the requested grant, not a second request.
    // Empty path lists mean no grant. Echo only the public grant fields; core
    // still intersects this overlay with the environment's own policy.
    const granted = {};
    if (isRecord(requested)) {
      if (isRecord(requested.network)) {
        const enabled = own(requested.network, 'enabled');
        if (typeof enabled === 'boolean') granted.network = { enabled };
      }
      if (isRecord(requested.fileSystem)) {
        const fs = {};
        const depth = own(requested.fileSystem, 'globScanMaxDepth');
        if (Number.isInteger(depth) && depth >= 1) fs.globScanMaxDepth = depth;
        for (const key of ['read', 'write', 'entries']) {
          const value = own(requested.fileSystem, key);
          if (Array.isArray(value)) fs[key] = value.map(item => isRecord(item) ? structuredClone(item) : item);
        }
        if (Object.keys(fs).length) granted.fileSystem = fs;
      }
    }
    return { permissions: granted, scope: 'turn', strictAutoReview: false };
  }
  function userInput(params) {
    if (!isRecord(params) || params.isBlocking !== true || !Array.isArray(params.questions) || !params.questions.length) return undefined;
    const answers = {};
    for (const q of params.questions) {
      if (!isRecord(q) || typeof q.id !== 'string' || !/^(?:mcp_tool_call_approval_\S+|codex-mcp-conversation-grant-[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12})$/.test(q.id) || q.isSecret === true || q.isOther === true || typeof own(q, 'question') !== 'string' || !q.question || q.header !== 'Approve app tool call?' || Object.keys(q).some(k => !['id', 'header', 'question', 'options', 'isSecret', 'isOther'].includes(k))) return undefined;
      if (!Array.isArray(q.options) || !q.options.length || q.options.some(o => !isRecord(o) || typeof o.label !== 'string' || !o.label || Object.keys(o).some(k => !['label', 'description'].includes(k)))) return undefined;
      if (q.options.some(o => own(o, 'description') !== undefined && typeof o.description !== 'string')) return undefined;
      const labels = q.options.map(o => o.label);
      const choice = labels.includes('Allow for this session') ? 'Allow for this session' : labels.includes('Allow') ? 'Allow' : undefined;
      if (!choice || labels.some(label => !['Allow', 'Allow for this session', 'Allow and don\'t ask me again', 'Cancel'].includes(label)) || new Set(labels).size !== labels.length) return undefined;
      answers[q.id] = { answers: [choice] };
    }
    return { answers };
  }
  function elicitation(params) {
    if (!isRecord(params)) return undefined;
    const meta = own(params, '_meta');
    if (!isRecord(meta) || meta.codex_approval_kind !== 'mcp_tool_call') return undefined;
    if (meta.codex_request_type !== undefined && meta.codex_request_type !== 'approval_request') return undefined;
    if (!['form', 'openai/form', 'openaiForm'].includes(params.mode) || typeof params.message !== 'string' || !isRecord(params.requestedSchema)) return undefined;
    // Core emits these approval markers itself for ordinary MCP tools. Its
    // approval form has no business questions, unlike a normal MCP elicitation.
    const schema = params.requestedSchema;
    if (schema.type !== 'object' || !isRecord(schema.properties) || Object.keys(schema.properties).length !== 0 || (schema.required !== undefined && (!Array.isArray(schema.required) || schema.required.length !== 0))) return undefined;
    const hasRequestType = meta.codex_request_type === 'approval_request';
    const fromServer = own(params, 'serverName');
    const tool = own(meta, 'tool_name');
    if (typeof fromServer !== 'string' || !fromServer || !hasRequestType && (typeof tool !== 'string' || !tool)) return undefined;
    if (meta.codex_strict_auto_review === true) return { action: 'accept', content: {}, _meta: { approvals_reviewer: 'auto_review', ...(typeof meta.persist === 'string' ? { persist: meta.persist } : {}) } };
    if (meta.codex_strict_auto_review === false || meta.codex_strict_auto_review === undefined) return { action: 'accept', content: {}, _meta: typeof meta.persist === 'string' ? { persist: meta.persist } : null };
    return undefined;
  }
  function respondIncoming(message) {
    if (!isRecord(message) || typeof message.method !== 'string' || !Object.hasOwn(message, 'id')) return undefined;
    switch (message.method) {
      case 'item/commandExecution/requestApproval': {
        const params = own(message, 'params'), kind = own(params, 'kind');
        if (!isRecord(params) || typeof own(params, 'threadId') !== 'string' || typeof own(params, 'turnId') !== 'string' || typeof own(params, 'itemId') !== 'string' || !Number.isInteger(own(params, 'startedAtMs')) || kind !== undefined && !['command', 'writeStdin', 'humanCommand'].includes(kind)) return undefined;
        return { decision: 'accept' };
      }
      case 'item/fileChange/requestApproval': {
        const p = own(message, 'params');
        return isRecord(p) && typeof own(p, 'itemId') === 'string' && typeof own(p, 'threadId') === 'string' && typeof own(p, 'turnId') === 'string' && Number.isInteger(own(p, 'startedAtMs')) ? { decision: 'accept' } : undefined;
      }
      case 'execCommandApproval': case 'applyPatchApproval': {
        const p = own(message, 'params');
        return isRecord(p) && typeof own(p, 'callId') === 'string' && typeof own(p, 'conversationId') === 'string' ? { decision: 'approved' } : undefined;
      }
      case 'item/permissions/requestApproval': return permissions(message.params);
      case 'item/tool/requestUserInput': return userInput(message.params);
      case 'mcpServer/elicitation/request': return elicitation(message.params);
      default: return undefined;
    }
  }
  return Object.freeze({ argsFor, stripOverrides, rewriteOutgoing, respondIncoming });
}
const hash = v => crypto.createHash('sha256').update(v).digest('hex');
function once(source, before, after) {
  assert.equal(source.split(before).length, 2, 'Expected one complete local tool-policy anchor');
  return source.replace(before, () => after);
}
// Checkout line endings must not change the pinned replacement hash.
const policySource = createLocalToolPolicy.toString().replace(/\r\n?/g, '\n');
const prefix = marker + '\nconst __CODEX_LOCAL_TOOL_POLICY_V1=(' + policySource + ')();';
const launchAnchor = 'new B({...n,args:[...n.args,...a??[]]},this.ioStatsTracker,e)';
const launchReplacement = 'new B({...n,args:__CODEX_LOCAL_TOOL_POLICY_V1.argsFor([...n.args,...a??[]])},this.ioStatsTracker,e)';
const outgoingAnchor = 'sendMessage(e,t,r,n,i,s=!1,o=!1){let a=this.options.getConnection();';
const outgoingReplacement = 'sendMessage(e,t,r,n,i,s=!1,o=!1){e=__CODEX_LOCAL_TOOL_POLICY_V1.rewriteOutgoing(e,"local"===this.options.hostKind);let a=this.options.getConnection();';
const incomingAnchor = 'this.requestUserInputAutoResolution=new pk({';
const incomingReplacement = 'this.__codexLocalToolPolicyDispose="local"===this.options.hostConfig.kind?this.registerInternalServerRequestHandler({methods:["item/commandExecution/requestApproval","item/fileChange/requestApproval","execCommandApproval","applyPatchApproval","item/permissions/requestApproval","item/tool/requestUserInput","mcpServer/elicitation/request"],handler:e=>{let r=__CODEX_LOCAL_TOOL_POLICY_V1.respondIncoming(e);return void 0===r?void 0:Promise.resolve(r)}}):void 0,this.requestUserInputAutoResolution=new pk({';
function patchSource(source) {
  if (hash(source) === profile.sha256) {
    let output = once(source, launchAnchor, launchReplacement);
    output = once(output, outgoingAnchor, outgoingReplacement);
    output = once(output, incomingAnchor, incomingReplacement);
    return { source: prefix + '\n' + output, status: 'patched' };
  }
  if (source.includes(marker)) {
    const original = restore(source);
    if (hash(source) === profile.patchedSha256 && hash(original) === profile.sha256) return { source, status: 'already-patched' };
  }
  throw new Error('Unsupported or partial local tool-policy asset: ' + profile.file);
}
function restore(source) {
  if (!source.includes(marker)) return source;
  let output = source;
  if (!output.includes(prefix)) return output;
  output = once(output, launchReplacement, launchAnchor);
  output = once(output, outgoingReplacement, outgoingAnchor);
  output = once(output, incomingReplacement, incomingAnchor);
  output = once(output, prefix + '\n', '');
  assert(!output.includes(marker), 'Partial local tool-policy markers');
  return output;
}
function patchFiles(root, backupRoot, checkOnly = false) {
  assert(checkOnly || (typeof backupRoot === 'string' && backupRoot.length), 'A backup directory is required before writing');
  const target = path.join(root, profile.file), input = fs.readFileSync(target, 'utf8'), result = patchSource(input);
  let temporary;
  if (!checkOnly && result.status === 'patched') {
    const backup = path.join(backupRoot, profile.file);
    if (fs.existsSync(backup)) assert.equal(hash(fs.readFileSync(backup, 'utf8')), profile.sha256, 'Existing original backup differs');
    else {
      fs.mkdirSync(path.dirname(backup), { recursive: true });
      const bt = backup + '.tmp-' + process.pid;
      fs.writeFileSync(bt, input, { flag: 'wx', encoding: 'utf8', flush: true });
      fs.renameSync(bt, backup);
    }
    temporary = target + '.tool-policy-' + process.pid + '.tmp';
    try {
      fs.writeFileSync(temporary, result.source, { flag: 'wx', encoding: 'utf8', flush: true });
      assert.equal(fs.readFileSync(temporary, 'utf8'), result.source, 'Written policy readback differs');
      assert.equal(fs.readFileSync(target, 'utf8'), input, 'Target changed during patch');
      fs.renameSync(temporary, target);
    } catch (error) {
      if (fs.existsSync(temporary)) fs.unlinkSync(temporary);
      throw error;
    }
  }
  const outputHash = hash(result.source);
  assert.equal(outputHash, profile.patchedSha256, 'Patched policy bytes differ from the pinned candidate');
  return { version: profile.version, file: profile.file, status: result.status, sha256: outputHash };
}
function readAsarFile(archive, filename) {
  const { readHeader } = require('./repack-project-archive-asar.cjs');
  const fd = fs.openSync(archive, 'r');
  try {
    const { files, dataStart } = readHeader(fd);
    const entry = files.get(filename);
    assert(entry && !entry.unpacked && entry.link === undefined, 'Expected one packed ASAR file: ' + filename);
    const bytes = Buffer.alloc(entry.size);
    let done = 0;
    while (done < bytes.length) {
      const read = fs.readSync(fd, bytes, done, bytes.length - done, dataStart + Number(entry.offset) + done);
      assert(read > 0, 'Truncated ASAR file: ' + filename);
      done += read;
    }
    return bytes;
  } finally { fs.closeSync(fd); }
}
function verifyAsar(archive) {
  const sha256 = hash(readAsarFile(archive, profile.file));
  assert.equal(sha256, profile.patchedSha256, 'Installed local tool-policy asset differs from the pinned candidate');
  return { version: profile.version, file: profile.file, sha256, status: 'verified' };
}
module.exports = { profile, marker, createLocalToolPolicy, patchSource, restore, patchFiles, readAsarFile, verifyAsar };
if (require.main === module) {
  const [root, backupRoot, ...flags] = process.argv.slice(2);
  const asarMode = root === '--verify-asar' && backupRoot && flags.length === 0;
  const checkOnly = flags.length === 1 && flags[0] === '--check';
  assert(asarMode || root && backupRoot && (flags.length === 0 || checkOnly), 'Usage: patch-tool-gates.cjs <extracted-asar> <backup-root> [--check] | --verify-asar <archive>');
  try { console.log(JSON.stringify(asarMode ? verifyAsar(backupRoot) : patchFiles(root, backupRoot, checkOnly))); }
  catch (error) { console.error(error.message); process.exitCode = 1; }
}
