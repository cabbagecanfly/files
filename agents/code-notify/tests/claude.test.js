'use strict';
// Runs the real status line and hook scripts against a throwaway home folder.
const assert = require('node:assert/strict');
const cp = require('child_process');
const fs = require('fs');
const os = require('os');
const path = require('path');
const test = require('node:test');

const id = 'session-123';
const script = name => path.join(__dirname, '../claude', name);

function dryRun(t, {statusline}) {
  const home = fs.mkdtempSync(path.join(os.tmpdir(), 'claude-hook-'));
  t.after(() => fs.rmSync(home, {recursive:true, force:true}));
  const opts = {encoding:'utf8', env:{...process.env, USERPROFILE:home, HOME:home}};
  const transcript = path.join(home, '.claude', 'projects', 'demo', `${id}.jsonl`);
  const ago = s => new Date(Date.now() - s * 1000).toISOString();
  fs.mkdirSync(path.dirname(transcript), {recursive:true});
  fs.writeFileSync(transcript, [
    {type:'user', uuid:'prompt-1', timestamp:ago(5), message:{content:'hi'}},
    {type:'assistant', timestamp:ago(1), effort:'high', message:{id:'m1', model:'claude-opus-5-6',
      usage:{input_tokens:2, cache_creation_input_tokens:8, cache_read_input_tokens:90, output_tokens:7}}}
  ].map(r => JSON.stringify(r) + '\n').join(''));
  if (statusline) {
    const row = cp.spawnSync('node', [script('statusline-command.js')], {...opts, input:JSON.stringify({session_id:id, ...statusline})});
    assert.match(row.stdout, /5h 60% left/);
  }
  const hook = cp.spawnSync('node', [script('claude-notify.js'), '--hook', '--dry-run'], {...opts, input:JSON.stringify({
    session_id:id, hook_event_name:'Stop', cwd:'C:/dev/demo', transcript_path:transcript, permission_mode:'auto'})});
  return JSON.parse(hook.stderr).metrics;
}

test('status line snapshot reaches the notification', t => {
  const resets_at = Math.floor(Date.now() / 1000) + 3600;
  const m = dryRun(t, {statusline:{context_window:{used_percentage:12, context_window_size:1000000},
    rate_limits:{five_hour:{used_percentage:40, resets_at}, seven_day:{used_percentage:7, resets_at}}}});
  assert.deepEqual(m.rate_limit_used_percent, {primary:40, secondary:7});
  assert.deepEqual(m.rate_limit_resets_at, {primary:resets_at, secondary:resets_at});
  assert.equal(m.context_percent_approx, 12);
  assert.equal(m.reasoning_effort, 'high');
  assert.equal(m.mode, 'auto');
});

test('without a snapshot the transcript details still arrive', t => {
  const m = dryRun(t, {});
  assert.equal(m.rate_limit_used_percent, undefined);
  assert.equal(m.reasoning_effort, 'high');
  assert.deepEqual(m.turn_tokens, {input_tokens:100, output_tokens:7});
});
