// Every style, every sample scenario, a spread of terminal widths:
//   - no line wider than COLUMNS - 4 (Claude Code truncates past that)
//   - no leaked object/method text, no stderr, exit 0
//   - a sane number of lines
// plus one run per style on real stdin JSON, to cover the collection path.
//
//   node test/statusline/styles-check.mjs [--platform windows|linux|macos] [--only quiet,gauges]

import { spawnSync } from 'node:child_process';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';
import { bashSession, hostPlatform } from './bash-session.mjs';

const repo = join(dirname(fileURLToPath(import.meta.url)), '..', '..');
const argv = process.argv.slice(2);
const platform = argv.includes('--platform') ? argv[argv.indexOf('--platform') + 1] : hostPlatform;

const ALL_STYLES = ['classic', 'quiet', 'gauges', 'editor', 'capsules'];
const only = argv.includes('--only') ? argv[argv.indexOf('--only') + 1].split(',') : null;
const STYLES = only ? ALL_STYLES.filter(s => only.includes(s)) : ALL_STYLES;
const SCENARIOS = ['calm', 'busy', 'critical'];
const WIDTHS = [60, 70, 80, 90, 100, 120, 140, 180];
const LINES = { classic: [3, 4], quiet: [1, 2], gauges: [2, 3], editor: [2, 3], capsules: [2, 3] };
const JUNK = /System\.|Exception|\bvoid |\bAdd\(|\$null|Hashtable|Object\[\]|: line \d+|command not found|unbound variable|syntax error/;

// pwsh on Windows; bash natively on Linux/macOS hosts, or via WSL / the bash
// 3.2 container from Windows (see bash-session.mjs).
let cleanup = () => {};
let cwdFor = repo;
function runner() {
  if (platform === 'windows') {
    const script = join(repo, 'windows', 'lib', 'statusline-command.ps1');
    return (args, input, env = {}) => spawnSync('pwsh', ['-NoProfile', '-File', script, ...args],
      { input, cwd: repo, encoding: 'utf8', env: { ...process.env, ...env } });
  }
  const script = `${platform === 'macos' ? 'MACOS' : 'Linux'}/lib/statusline-command.sh`;
  const toBash = args => args.map(a => a.replace(/^-([A-Z])/, (_, c) => '--' + c.toLowerCase()));
  const b = bashSession(platform, repo);
  cleanup = b.cleanup;
  cwdFor = b.repo;
  return (args, input, env = {}) => b.run(['bash', script, ...toBash(args)], input, env);
}
const run = runner();
const visible = s => [...s.replace(/\x1b\[[0-9;]*m/g, '')].length;

let failures = 0, checks = 0;
const fail = (what, detail) => { failures++; console.log(`  FAIL  ${what}\n        ${detail}`); };

function check(label, res, style, cols) {
  checks++;
  if (res.status !== 0) return fail(label, `exit ${res.status}: ${(res.stderr || '').trim().slice(0, 200)}`);
  if ((res.stderr || '').trim()) return fail(label, `stderr: ${res.stderr.trim().slice(0, 200)}`);
  const lines = res.stdout.replace(/\r/g, '').replace(/\n+$/, '').split('\n');
  const [lo, hi] = LINES[style];
  if (lines.length < lo || lines.length > hi) return fail(label, `${lines.length} lines, expected ${lo}-${hi}`);
  for (const [i, l] of lines.entries()) {
    const plain = l.replace(/\x1b\[[0-9;]*m/g, '');
    if (JUNK.test(plain)) return fail(label, `line ${i + 1} leaks: ${plain.slice(0, 120)}`);
    if (style !== 'classic' && cols && visible(l) > cols - 4) return fail(label, `line ${i + 1} is ${visible(l)} wide > ${cols - 4}`);
  }
}

console.log(`styles-check on ${platform}`);
for (const style of STYLES) {
  for (const sc of SCENARIOS) {
    for (const cols of WIDTHS) {
      check(`${style}/${sc}@${cols}`, run(['-Preview', style, '-Scenario', sc, '-Cols', String(cols)]), style, cols);
    }
  }
  // the real collection path, on this repo
  const now = Math.floor(Date.now() / 1000);
  const json = JSON.stringify({
    session_id: `styles-check-${process.pid}`, cwd: cwdFor, workspace: { current_dir: cwdFor },
    model: { id: 'claude-opus-5-5', display_name: 'Opus 5.5' }, effort: { level: 'high' },
    cost: { total_cost_usd: 2.5, total_duration_ms: 1800000, total_lines_added: 10, total_lines_removed: 2 },
    context_window: { total_input_tokens: 300000, total_output_tokens: 900, used_percentage: 30, remaining_percentage: 70 },
    rate_limits: { five_hour: { used_percentage: 40, resets_at: now + 7200 }, seven_day: { used_percentage: 20, resets_at: now + 4 * 86400 } },
    prompt_cache: { warm: true, caching_observed: true, ttl: '5m', expires_at: now + 200, recache_tokens_if_cold: 300000 },
  });
  check(`${style}/stdin@120`, run([], json, { CLAUDEFY_STYLE: style, COLUMNS: '120' }), style, 120);
}
cleanup();
console.log(failures ? `\n${failures} of ${checks} checks failed` : `\nall ${checks} checks passed`);
process.exit(failures ? 1 : 0);
