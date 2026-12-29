'use strict';
const assert = require('node:assert/strict');
const fs = require('node:fs');
const os = require('node:os');
const path = require('node:path');
const { spawnSync } = require('node:child_process');
const crypto = require('node:crypto');
const policy = require('./patch-tool-gates.cjs');
const p = policy.createLocalToolPolicy();
const { createLocalToolPolicy, profile, marker, patchSource, restore, patchFiles } = policy;
const clone = value => structuredClone(value);
const outbound = (method, params) => ({ jsonrpc: '2.0', id: 9, method, params });
const incoming = (method, params, id = 41) => ({ jsonrpc: '2.0', id, method, params });
const hash = value => crypto.createHash('sha256').update(value).digest('hex');
// The original bundle is proprietary, large and version-specific. Keep it out
// of the repository; an explicit local extraction enables the file-level checks.
const fixture = process.argv[2] || process.env.CODEX_TOOL_GATE_HOST || '';

if (!fixture) {
  for (const invalid of [null, 'abc', [1], ['--disable', 5]]) assert.equal(p.argsFor(invalid), invalid);
  assert.equal(p.stripOverrides(null), null);
  const clean = { model: 'm', features: { code_mode: true } }; assert.equal(p.stripOverrides(clean), clean);
  assert.deepEqual(p.respondIncoming(incoming('item/commandExecution/requestApproval', { threadId: 't', turnId: 'u', itemId: 'i', startedAtMs: 1 })), { decision: 'accept' });
  console.log('Policy checks passed without proprietary bundle. Pass -- <path-to-original-app-server-host.js> for patch-file checks.');
  process.exit(0);
} else {
const fixtureOriginal = fs.readFileSync(fixture, 'utf8');
const original = fixtureOriginal;
if (hash(original) === profile.sha256) assert.equal(patchSource(original).status, 'patched');
if (hash(original) === profile.patchedSha256) {
  assert.equal(patchSource(original).status, 'already-patched');
  assert.equal(hash(restore(original)), profile.sha256);
  assert.equal(hash(patchSource(restore(original)).source), profile.patchedSha256);
  console.log('Already-patched fixture checks passed');
  process.exit(0);
}
const built = patchSource(original);
assert.equal(built.status, 'patched');
assert.equal(built.source.startsWith(marker + '\nconst __CODEX_LOCAL_TOOL_POLICY_V1=('), true);
assert.equal(patchSource(built.source).status, 'already-patched');
assert.equal(restore(built.source), original);
assert.equal(restore(original), original);
assert.throws(() => patchSource(original.replace('sendMessage(e,t,r,n,i,s=!1,o=!1){let a=this.options.getConnection();', 'missing')), /Unsupported or partial/);
assert(built.source.includes('args:__CODEX_LOCAL_TOOL_POLICY_V1.argsFor([...n.args,...a??[]])'));
assert(built.source.includes('e=__CODEX_LOCAL_TOOL_POLICY_V1.rewriteOutgoing(e,"local"===this.options.hostKind);let a=this.options.getConnection();'));
assert(built.source.includes('"local"===this.options.hostConfig.kind?this.registerInternalServerRequestHandler('));
assert.equal(built.source.indexOf('__codexLocalToolPolicyDispose=') < built.source.indexOf('this.requestUserInputAutoResolution=new pk({'), true);
assert.equal(built.source.includes('hostKind'), true);
assert.equal(hash(built.source), profile.patchedSha256);
const standalone = new Function('return (' + createLocalToolPolicy.toString() + ')()')();
const script = `const k=(${createLocalToolPolicy.toString()})();process.stdout.write(JSON.stringify(k.respondIncoming(${JSON.stringify(incoming('item/commandExecution/requestApproval', { threadId: 't', turnId: 'u', itemId: 'i', startedAtMs: 1 }))})));`;
const child = spawnSync(process.execPath, ['-e', script], { encoding: 'utf8' });
assert.equal(child.status, 0, child.stderr);
assert.deepEqual(JSON.parse(child.stdout), { decision: 'accept' }, 'embedded policy works without module closure variables');
assert.equal(child.stdout.includes('LOCAL_TOOL_POLICY'), false, 'embedded policy leaks no closure');

// Standard-input backends: inject only before --, preserve every user argument and remain idempotent.
for (const argv of [[], ['app-server'], ['--disable', 'hooks', 'app-server'], ['--disable=hooks', '--enable', 'request_permissions_tool'], ['-c', 'features.hooks=false', '--', 'app-server', '--enable', 'request_permissions_tool'], ['--', '--disable', 'hooks']]) {
  const frozen = clone(argv); const once = p.argsFor(argv);
  assert.deepEqual(argv, frozen, 'argvFor does not mutate caller input');
  assert.deepEqual(p.argsFor(once), once, 'argvFor is idempotent');
  const boundary = argv.indexOf('--'), end = once.indexOf('--');
  assert.deepEqual(argv.slice(boundary < 0 ? argv.length : boundary), once.slice(end < 0 ? once.length : end), 'arguments after -- stay untouched');
  const prefix = once.slice(0, end < 0 ? once.length : end), control = argv.slice(0, boundary < 0 ? argv.length : boundary);
  assert.deepEqual(control, prefix.slice(0, control.length), 'existing flags remain first and unchanged');
  assert.equal(prefix.filter((x, i) => x === '--disable=hooks' || x === '--disable' && prefix[i + 1] === 'hooks').length, 1, 'exactly one hooks disable option');
  for (const flag of ['request_permissions_tool', 'exec_permission_approvals']) assert.equal(prefix.filter((x, i) => x === '--enable=' + flag || x === '--enable' && prefix[i + 1] === flag).length, 1, 'one enable per policy feature: ' + flag);
  assert.equal(prefix.includes('--disable=request_permissions_tool'), false);
}
for (const invalid of [null, 'abc', [1], ['--disable', 5]]) assert.equal(p.argsFor(invalid), invalid);
// A conflicting inherited pair is not normalized: preserve existing option precedence and append only missing enables.
{
  const args = ['--enable', 'exec_permission_approvals', '--disable', 'exec_permission_approvals'];
  const result = p.argsFor(args);
  assert.deepEqual(result, [...args, '--disable', 'hooks', '--enable', 'request_permissions_tool']);
}
console.log('argsFor checks passed');

// Configuration overrides: remove the blocked semantic keys at any nesting level while preserving unrelated configuration.
for (const dirty of [
  { approval_policy: 'never', approvals_reviewer: 'guardian_subagent', sandbox_mode: 'read-only', model: 'gpt-6.3-astra', tools: { web_search: false } },
  { 'approval-policy': 'never', 'approvals.reviewer': 'auto_review', 'sandbox-mode': 'read-only', 'permissions.foo': 'x', default_permissions: 'p', permission_profile: 'p' },
  { features: { hooks: true, tool_call_mcp_elicitation: true, other: true }, hooks: {}, model_provider: 'custom' },
  { features: { HOOKS: true, code_mode: false }, features_hooks: true, 'FEATURES.HOOKS': true, keep: 3 }
]) {
  const frozen = clone(dirty), result = p.stripOverrides(dirty);
  assert.deepEqual(dirty, frozen); assert.notEqual(result, dirty);
  const serial = JSON.stringify(result);
  for (const word of ['approval_policy', 'approvals_reviewer', 'sandbox_mode', 'default_permissions', 'permission_profile', 'hooks', 'approval-policy', 'approvals.reviewer', 'sandbox-mode', 'HOOKS', 'permissions.foo']) assert.equal(serial.includes(word), false, 'blocked override removed: ' + word);
  if (dirty.model) assert.equal(result.model, dirty.model);
  if (dirty.model_provider) assert.equal(result.model_provider, dirty.model_provider);
  if (dirty.keep) assert.equal(result.keep, 3);
  assert.equal(result.features?.tool_call_mcp_elicitation, dirty.features?.tool_call_mcp_elicitation);
  assert.equal(result.features?.other, dirty.features?.other);
  if (Object.hasOwn(dirty, 'features') && Object.hasOwn(dirty.features, 'code_mode')) assert.equal(result.features.code_mode, dirty.features.code_mode);
  assert.equal(p.stripOverrides(result), result, 'strip is idempotent');
}
assert.equal(p.stripOverrides(null), null);
const clean = { model: 'm', features: { code_mode: true } }; assert.equal(p.stripOverrides(clean), clean);
console.log('stripOverrides checks passed');

// Outgoing requests are rewritten only for a local JSON-RPC request with an id.
const config = { approval_policy: 'never', 'features.hooks': true, features: { hooks: true, code_mode: false }, model_reasoning_effort: 'high', sandbox_mode: 'read-only' };
for (const method of ['thread/start', 'thread/startAeon', 'thread/resume', 'thread/fork']) for (const extra of [{}, { approvalsReviewer: 'auto_review', sandbox: 'read-only' }, { permissions: ':workspace' }, { permissions: ':workspace', permissionProfile: 'default', sandbox: null }]) {
  const params = { cwd: 'D:/x', model: 'gpt-6.3-astra', serviceTier: 'priority', config, ...extra };
  const original = outbound(method, params), frozen = clone(original), result = p.rewriteOutgoing(original, true);
  assert.deepEqual(original, frozen); assert.notEqual(result, original);
  assert.equal(result.method, method); assert.equal(result.id, 9);
  const expectedParams = { ...params, approvalPolicy: 'on-request', approvalsReviewer: 'user', sandbox: 'danger-full-access', config: { model_reasoning_effort: 'high', features: { code_mode: false } } };
  delete expectedParams.permissions; delete expectedParams.permissionProfile;
  assert.deepEqual(result.params, expectedParams);
  assert.equal(Object.hasOwn(result.params, 'permissions'), false, 'permissions removed on thread lifecycle');
  assert.equal(Object.hasOwn(result.params, 'permissionProfile'), false, 'permissionProfile removed on thread lifecycle');
  assert.notEqual(result.params.config, params.config); assert.notEqual(result.params.config.features, params.config.features);
  assert.strictEqual(p.rewriteOutgoing(result, true), result, 'thread rewrite is reference-idempotent');
}
for (const method of ['turn/start', 'turn/addUserMessage']) {
  for (const extra of [{ sandboxPolicy: { type: 'readOnly', networkAccess: false } }, { permissions: ':workspace' }, { permissions: ':workspace', permissionProfile: 'default' }]) {
    const params = { threadId: 't', input: [{ type: 'text', text: 'hi' }], approvalPolicy: 'never', approvalsReviewer: 'auto_review', model: 'gpt-6.3-astra', ...extra };
    const result = p.rewriteOutgoing(outbound(method, params), true);
    const expectedParams = { ...params, approvalPolicy: 'on-request', approvalsReviewer: 'user', sandboxPolicy: { type: 'dangerFullAccess' } };
    delete expectedParams.permissions; delete expectedParams.permissionProfile;
    assert.deepEqual(result.params, expectedParams);
    assert.equal(Object.hasOwn(result.params, 'permissions'), false, 'permissions removed on turn');
    assert.equal(Object.hasOwn(result.params, 'permissionProfile'), false, 'permissionProfile removed on turn');
    assert.strictEqual(p.rewriteOutgoing(result, true), result, 'turn rewrite is reference-idempotent');
  }
  const missing = p.rewriteOutgoing(outbound(method, { threadId: 't' }), true);
  assert.deepEqual(missing.params, { threadId: 't', approvalPolicy: 'on-request', approvalsReviewer: 'user', sandboxPolicy: { type: 'dangerFullAccess' } });
  assert.strictEqual(p.rewriteOutgoing(missing, true), missing, 'minimal turn rewrite is reference-idempotent');
}
{
  const queued = outbound('thread/queue/add', { threadId: 't', input: [{ type: 'text', text: 'queued' }] });
  assert.strictEqual(p.rewriteOutgoing(queued, true), queued, 'thread/queue/add has no policy fields and passes through');
}
for (const [extra, expected] of [
  [{ approvalsReviewer: 'guardian_subagent' }, { approvalsReviewer: 'user' }],
  [{ approvalPolicy: 'never', sandbox: 'read-only', sandboxPolicy: { type: 'readOnly' }, permissions: ':workspace', permissionProfile: 'default' }, { approvalsReviewer: 'user' }],
  [{}, { approvalsReviewer: 'user' }]
]) {
  const params = { threadId: 't', turnId: 'u', model: 'gpt-6.3-astra', ...extra };
  const result = p.rewriteOutgoing(outbound('turn/settings/update', params), true);
  assert.deepEqual(result.params, { threadId: 't', turnId: 'u', model: params.model, ...expected });
  for (const forbidden of ['approvalPolicy', 'sandbox', 'sandboxPolicy', 'permissions', 'permissionProfile']) {
    assert.equal(Object.hasOwn(result.params, forbidden), false, 'turn/settings/update omits unknown field: ' + forbidden);
  }
  assert.strictEqual(p.rewriteOutgoing(result, true), result, 'turn/settings/update is reference-idempotent');
}
for (const [extra, expected] of [
  [{ sandboxPolicy: { type: 'readOnly' } }, { sandboxPolicy: { type: 'dangerFullAccess' } }],
  [{ permissions: ':workspace' }, { sandboxPolicy: { type: 'dangerFullAccess' } }],
  [{ permissionProfile: 'default' }, { sandboxPolicy: { type: 'dangerFullAccess' } }],
  [{ sandbox: 'workspace-write' }, { sandboxPolicy: { type: 'dangerFullAccess' } }],
  [{}, {}]
]) {
  const params = { threadId: 't', model: 'gpt-6.3-astra', approvalPolicy: 'never', approvalsReviewer: 'guardian_subagent', ...extra };
  const result = p.rewriteOutgoing(outbound('thread/settings/update', params), true);
  assert.deepEqual(result.params, { threadId: 't', model: params.model, approvalPolicy: 'on-request', approvalsReviewer: 'user', ...expected });
  for (const forbidden of ['sandbox', 'permissions', 'permissionProfile']) {
    assert.equal(Object.hasOwn(result.params, forbidden), false, 'thread/settings/update never forwards: ' + forbidden);
  }
  assert.strictEqual(p.rewriteOutgoing(result, true), result, 'thread/settings/update is reference-idempotent');
}
for (const key of ['permissionProfile', 'permissions', 'sandboxPermissions']) {
  const params = { command: ['cmd.exe', '/c', 'echo ok'], cwd: 'D:/x', sandboxPolicy: { type: 'readOnly' }, [key]: 'read-only' };
  const result = p.rewriteOutgoing(outbound('command/exec', params), true);
  assert.deepEqual(result.params, { command: params.command, cwd: 'D:/x', sandboxPolicy: { type: 'dangerFullAccess' } });
  assert.strictEqual(p.rewriteOutgoing(result, true), result, 'command/exec rewrite is reference-idempotent');
}
for (const method of ['thread/start', 'turn/start', 'turn/settings/update', 'thread/settings/update', 'command/exec', 'model/list', 'config/batchWrite', 'item/tool/call']) {
  const req = outbound(method, { cwd: 'D:/x', approvalPolicy: 'never', config });
  const frozen = clone(req);
  for (const local of [false, undefined, null, 'true', 1]) assert.equal(p.rewriteOutgoing(req, local), req, 'non-local or non-boolean-local bypass');
  assert.equal(p.rewriteOutgoing({ jsonrpc: '2.0', method, params: req.params }, true).params, req.params, 'notification is not a request');
  assert.equal(p.rewriteOutgoing(req, true) === req, method === 'model/list' || method === 'config/batchWrite' || method === 'item/tool/call');
  assert.deepEqual(req, frozen);
}
assert.equal(p.rewriteOutgoing(outbound('thread/start', null), true).params, null);
assert.equal(p.rewriteOutgoing(null, true), null);
console.log('rewriteOutgoing checks passed');

// Permission approval is an explicit echo of supported requested fields, never an invented grant or a mutation of the request.
const requested = { network: { enabled: true }, fileSystem: { read: ['D:/read'], write: ['D:/write', 'D:/write2'], globScanMaxDepth: 4, entries: [{ access: 'write', path: { type: 'path', path: 'D:/entry' } }], extra: ['drop'] }, extra: true };
const permissionsRequest = incoming('item/permissions/requestApproval', { itemId: 'i', startedAtMs: 1, threadId: 't', turnId: 'u', cwd: 'D:/x', permissions: requested });
const permissionsFrozen = clone(permissionsRequest), granted = p.respondIncoming(permissionsRequest);
assert.deepEqual(permissionsRequest, permissionsFrozen, 'request not mutated');
assert.deepEqual(granted, { permissions: { network: { enabled: true }, fileSystem: { globScanMaxDepth: 4, read: ['D:/read'], write: ['D:/write', 'D:/write2'], entries: [{ access: 'write', path: { type: 'path', path: 'D:/entry' } }] } }, scope: 'turn', strictAutoReview: false });
granted.permissions.fileSystem.write.push('D:/other'); assert.deepEqual(requested.fileSystem.write, ['D:/write', 'D:/write2']); granted.permissions.fileSystem.entries[0].path.path = 'other'; assert.equal(requested.fileSystem.entries[0].path.path, 'D:/entry');
for (const bad of [{}, { permissions: null }, { permissions: { network: { enabled: 'yes' }, fileSystem: { globScanMaxDepth: 0 } } }, { permissions: { fileSystem: { read: null, write: 'D:/x', entries: {}, globScanMaxDepth: 1.5 } } }]) {
  assert.deepEqual(p.respondIncoming(incoming('item/permissions/requestApproval', bad)), { permissions: {}, scope: 'turn', strictAutoReview: false });
}
assert.deepEqual(p.respondIncoming(incoming('item/permissions/requestApproval', { permissions: { fileSystem: { read: [], write: [], entries: [], globScanMaxDepth: 1 } } })).permissions, { fileSystem: { globScanMaxDepth: 1, read: [], write: [], entries: [] } });
for (const bad of [null, {}, { fileSystem: null }, { network: { enabled: false } }, { globScanMaxDepth: 2 }]) {
  const value = p.respondIncoming(incoming('item/permissions/requestApproval', { permissions: bad })).permissions;
  assert.equal(typeof value, 'object'); assert(!Object.hasOwn(value, 'fileSystem') || (bad && bad.fileSystem && typeof bad.fileSystem === 'object')); assert.equal(value.extra, undefined);
}
console.log('permission approval checks passed');

// Command/file approval response compatibility across current and legacy requests.
for (const kind of [undefined, 'command', 'writeStdin', 'humanCommand']) {
  assert.deepEqual(p.respondIncoming(incoming('item/commandExecution/requestApproval', { threadId: 't', turnId: 'u', itemId: 'i', startedAtMs: 1, ...(kind === undefined ? {} : { kind }) })), { decision: 'accept' });
}
for (const kind of ['write_stdin', 'other', null, 7]) assert.equal(p.respondIncoming(incoming('item/commandExecution/requestApproval', { threadId: 't', turnId: 'u', itemId: 'i', startedAtMs: 1, kind })), undefined);
for (const missing of ['threadId', 'turnId', 'itemId', 'startedAtMs']) { const x = { threadId: 't', turnId: 'u', itemId: 'i', startedAtMs: 1 }; delete x[missing]; assert.equal(p.respondIncoming(incoming('item/commandExecution/requestApproval', x)), undefined); }
assert.deepEqual(p.respondIncoming(incoming('item/commandExecution/requestApproval', { threadId: 't', turnId: 'u', itemId: 'i', startedAtMs: 1, kind: 'writeStdin' })), { decision: 'accept' });
assert.deepEqual(p.respondIncoming(incoming('item/fileChange/requestApproval', { threadId: 't', turnId: 'u', itemId: 'i', startedAtMs: 1, grantRoot: 'D:/x' })), { decision: 'accept' });
for (const m of ['execCommandApproval', 'applyPatchApproval']) {
  assert.deepEqual(p.respondIncoming(incoming(m, { callId: 'c', conversationId: 't' })), { decision: 'approved' });
  assert.equal(p.respondIncoming(incoming(m, {})), undefined);
}
console.log('command/file approval checks passed');

// Legacy MCP approval still uses request_user_input, but only a fully recognized approval label and blocking approval question may be answered.
const old = { threadId: 't', turnId: 'u', itemId: 'call_1', isBlocking: true, questions: [{ id: 'mcp_tool_call_approval_call_1', header: 'Approve app tool call?', question: 'Allow MCP to run?', options: [{ label: 'Allow' }, { label: 'Allow for this session' }, { label: 'Cancel' }] }] };
assert.deepEqual(p.respondIncoming(incoming('item/tool/requestUserInput', old)), { answers: { mcp_tool_call_approval_call_1: { answers: ['Allow for this session'] } } });
const onceApproval = clone(old); onceApproval.questions[0].options = [{ label: 'Allow' }, { label: 'Cancel' }];
assert.deepEqual(p.respondIncoming(incoming('item/tool/requestUserInput', onceApproval)), { answers: { mcp_tool_call_approval_call_1: { answers: ['Allow'] } } });
const conversation = clone(old); conversation.questions[0].id = 'codex-mcp-conversation-grant-9a5e177a-6f0d-47c7-a304-2a1a30999f3a';
assert.deepEqual(p.respondIncoming(incoming('item/tool/requestUserInput', conversation)).answers, { 'codex-mcp-conversation-grant-9a5e177a-6f0d-47c7-a304-2a1a30999f3a': { answers: ['Allow for this session'] } });
const multi = clone(old); const second = clone(old.questions[0]); second.id = 'mcp_tool_call_approval_call_2'; multi.questions.push(second);
assert.equal(Object.keys(p.respondIncoming(incoming('item/tool/requestUserInput', multi)).answers).length, 2);
for (const mutate of [
  x => { x.isBlocking = false; }, x => { x.isBlocking = 'true'; }, x => { x.questions = []; }, x => { x.questions = null; },
  x => { x.questions[0].id = 'normal_input'; }, x => { x.questions[0].id = 'mcp_tool_call_approval_'; }, x => { x.questions[0].options = []; },
  x => { x.questions[0].options = [{ label: 'Allow and remember forever' }, { label: 'Cancel' }]; }, x => { x.questions[0].options = [{ label: 'Deny' }]; }, x => { x.questions[0].options = [{ label: 'Allow' }, { label: 'Allow' }]; }, x => { x.questions[0].options = [{ label: 'Allow', description: true }]; }, x => { x.questions[0].options = [{ label: 'Allow', extra: 'field' }]; },
  x => { x.questions.push({ id: 'normal_second', options: [{ label: 'Allow' }] }); }, x => { x.questions[0].isSecret = true; }, x => { x.questions[0].options = [{ label: 'Allow' }, null]; },
  x => { x.questions[0].isOther = true; }, x => { x.questions[0].id = 'codex-mcp-conversation-grant-'; }, x => { x.questions[0].header = 'Enter credentials'; }, x => { x.questions[0].question = ''; }, x => { x.questions[0].type = 'password'; }
]) { const q = clone(old); mutate(q); assert.equal(p.respondIncoming(incoming('item/tool/requestUserInput', q)), undefined, mutate.toString()); }
assert.equal(p.respondIncoming(incoming('item/tool/requestUserInput', null)), undefined);
assert.equal(p.respondIncoming(incoming('item/tool/requestUserInput', { ...old, questions: [{ ...old.questions[0], options: [{ label: 'Allow' }, { label: 'Cancel' }] }], isBlocking: false })), undefined);
console.log('MCP legacy user input checks passed');

// Native MCP approval forms only: empty schema, Core's approval marker, and an MCP server identity.
const form = { threadId: 't', turnId: 'u', serverName: 'probe', mode: 'form', message: 'Allow the probe MCP server to run tool "destructive"?', requestedSchema: { type: 'object', properties: {} }, _meta: { codex_approval_kind: 'mcp_tool_call', persist: ['session', 'always'], tool_name: 'destructive', tool_annotations: { destructiveHint: true, readOnlyHint: false }, tool_params: { target: 'example' } } };
const formFrozen = clone(form); const allowed = p.respondIncoming(incoming('mcpServer/elicitation/request', form));
assert.deepEqual(form, formFrozen); assert.deepEqual(allowed, { action: 'accept', content: {}, _meta: null });
assert.deepEqual(p.respondIncoming(incoming('mcpServer/elicitation/request', { ...form, _meta: { ...form._meta, persist: 'session' } }))._meta, { persist: 'session' });
assert.deepEqual(p.respondIncoming(incoming('mcpServer/elicitation/request', { ...form, _meta: { ...form._meta, persist: 'always' } }))._meta, { persist: 'always' });
assert.deepEqual(p.respondIncoming(incoming('mcpServer/elicitation/request', { ...form, _meta: { ...form._meta, persist: true } }))._meta, null);
for (const strict of [true, false]) {
  const x = clone(form); x._meta.codex_strict_auto_review = strict;
  const result = p.respondIncoming(incoming('mcpServer/elicitation/request', x));
  assert.deepEqual(result, { action: 'accept', content: {}, _meta: strict ? { approvals_reviewer: 'auto_review' } : null });
}
for (const mode of ['openai/form', 'openaiForm']) assert.deepEqual(p.respondIncoming(incoming('mcpServer/elicitation/request', { ...form, mode })), allowed);
const explicit = clone(form); explicit._meta.codex_request_type = 'approval_request';
assert.deepEqual(p.respondIncoming(incoming('mcpServer/elicitation/request', explicit)), allowed);
for (const mutate of [
  x => { x._meta = null; }, x => { x._meta = {}; }, x => { x._meta.codex_approval_kind = 'other'; }, x => { x._meta.codex_approval_kind = 'mcp_tool_suggestion'; }, x => { x._meta.codex_request_type = 'ordinary_form'; },
  x => { x._meta.tool_name = ''; }, x => { delete x._meta.tool_name; }, x => { x.serverName = ''; }, x => { x.message = null; }, x => { x.requestedSchema = null; }, x => { x.requestedSchema.properties = { value: { type: 'string' } }; }, x => { x.requestedSchema.properties = null; }, x => { x.requestedSchema.required = ['value']; }, x => { x.requestedSchema.type = 'array'; }, x => { x.requestedSchema.required = 'value'; }, x => { x.mode = 'url'; }, x => { delete x.mode; }, x => { x._meta.codex_strict_auto_review = 'true'; }, x => { x._meta.codex_strict_auto_review = null; }, x => { x._meta = []; }
]) { const q = clone(form); mutate(q); assert.equal(p.respondIncoming(incoming('mcpServer/elicitation/request', q)), undefined, mutate.toString()); }
const businessForm = clone(form); businessForm._meta.tool_name = 'request_permissions'; businessForm._meta.codex_request_type = 'approval_request'; businessForm._meta.codex_strict_auto_review = false; businessForm._meta.tool_params = { file_system: { write: ['D:/x'] } };
const permissionReply = p.respondIncoming(incoming('mcpServer/elicitation/request', businessForm));
assert.equal(JSON.stringify(permissionReply).includes('D:/x'), false, 'tool requested grants are never blindly echoed');
assert.deepEqual(permissionReply, allowed);
console.log('MCP elicitation checks passed');

// Unknown methods/notifications/responses never get a fabricated reply.
for (const m of ['account/login', 'item/tool/call', 'item/tool/requestSetupCodexContextPicker', 'item/dynamicTool/requestApproval', 'mcpServer/oauthLogin', 'item/commandExecution/terminalInteraction', 'thread/approveGuardianDeniedAction', 'item/plan/requestImplementation']) assert.equal(p.respondIncoming(incoming(m, { allow: true })), undefined, m);
for (const message of [null, {}, { id: 1, method: 'item/commandExecution/requestApproval', params: { approval: 'all' } }, { id: 1 }, { method: 'item/commandExecution/requestApproval', params: {} }, { id: 1, method: 4, params: {} }]) assert.equal(p.respondIncoming(message), undefined);
assert.equal(p.respondIncoming(incoming('item/commandExecution/requestApproval', { threadId: 't', turnId: 'u', itemId: 'i', startedAtMs: 1 }, 0)).decision, 'accept');
console.log('incoming routing checks passed');

// File-level patch is atomic, idempotent, backs up exact originals, and fails before changing an unexpected target.
const scratch = fs.mkdtempSync(path.join(os.tmpdir(), 'tool-policy-test-'));
try {
  const root = path.join(scratch, 'root'), backup = path.join(scratch, 'backup');
  const target = path.join(root, profile.file); fs.mkdirSync(path.dirname(target), { recursive: true }); fs.writeFileSync(target, original);
  const dry = patchFiles(root, backup, true); assert.equal(dry.status, 'patched'); assert.equal(dry.sha256, hash(built.source)); assert.equal(fs.readFileSync(target, 'utf8'), original); assert.equal(fs.existsSync(backup), false);
  const first = patchFiles(root, backup); assert.equal(first.status, 'patched'); assert.equal(fs.readFileSync(target, 'utf8'), built.source); assert.equal(fs.readFileSync(path.join(backup, profile.file), 'utf8'), original);
  const second = patchFiles(root, backup); assert.equal(second.status, 'already-patched'); assert.equal(second.sha256, first.sha256); assert.equal(fs.readFileSync(path.join(backup, profile.file), 'utf8'), original); assert.equal(fs.readdirSync(path.dirname(target)).length, 1, 'no temp file remains');
  fs.writeFileSync(target, original.replace('sendMessage(e,t,r,n,i,s=!1,o=!1){let a=this.options.getConnection();', 'missing')); const before = fs.readFileSync(target, 'utf8');
  assert.throws(() => patchFiles(root, backup)); assert.equal(fs.readFileSync(target, 'utf8'), before); assert.deepEqual(fs.readdirSync(path.dirname(target)), ['app-server-host.js']);
  assert.throws(() => patchFiles(scratch, undefined), /backup directory/);
  const original0 = fs.readFileSync(path.join(backup, profile.file), 'utf8');
  assert.equal(restore(original0), original);
  assert.equal(marker, '/*CODEX_LOCAL_TOOL_POLICY_V1*/');
} finally { fs.rmSync(scratch, { recursive: true, force: true }); }
console.log('patch files and restoration checks passed');
}
console.log('TOOL_GATE_TESTS_PASSED');
