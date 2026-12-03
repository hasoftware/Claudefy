// Classic must stay byte-for-byte what 1.5.2 rendered. This runs the status
// line from a baseline git revision and the one in the working tree on the
// same inputs, side by side, and fails on any difference.
//
//   node test/statusline/classic-diff.mjs [--platform windows|linux|macos] [--show] [baseline-rev]
//
// --platform defaults to the host. On Linux and macOS the bash script runs
// natively (CI does this on real runners). From Windows:
//   linux    bash 5 in WSL (Ubuntu-24.04)
//   macos    bash 3.2 in the official bash:3.2 container, with shims for the
//            BSD forms of date/stat — the refactor and bash 3.2 compatibility,
//            not BSD userland itself (CI's macos runner covers that).
//
// Values that legitimately move between two back-to-back runs — the clock and
// the CPU/RAM sample — are masked, and so is the version number.

import { execFileSync, spawnSync } from 'node:child_process';
import { mkdtempSync, writeFileSync, rmSync, mkdirSync, existsSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join, dirname } from 'node:path';
import { fileURLToPath } from 'node:url';
import { bashSession, hostPlatform } from './bash-session.mjs';

const repo = join(dirname(fileURLToPath(import.meta.url)), '..', '..');
const argv = process.argv.slice(2);
const SHOW = argv.includes('--show');
const platform = argv.includes('--platform') ? argv[argv.indexOf('--platform') + 1] : hostPlatform;
const git = (...a) => execFileSync('git', a, { cwd: repo, encoding: 'utf8', stdio: ['ignore', 'pipe', 'pipe'] });
let rev = argv.filter((a, i) => !a.startsWith('--') && argv[i - 1] !== '--platform')[0];
if (!rev) { try { git('rev-parse', '--verify', '--quiet', 'v1.5.2^{commit}'); rev = 'v1.5.2'; } catch { rev = 'HEAD'; } }

// --- the fixture: a transcript and a throwaway repo that trips every git
// widget the real checkout doesn't (feature branch, stash, a 300+ line pile,
// far behind main, a guaranteed conflict, an un-ignored .env, a package.json).
// One bash script builds it, so the same fixture exists on every platform.
const SETUP = String.raw`
set -e
F="$1"; rm -rf "$F"; mkdir -p "$F"
{ for i in $(seq 12); do echo '{"type":"user","message":{"content":"hi"}}'; done
  for i in $(seq 6); do if [ $((i % 2)) = 1 ]; then n=Edit; else n=Read; fi
    echo '{"type":"assistant","message":{"content":[{"type":"tool_use","name":"'$n'"}]}}'; done
  echo '{"type":"system","subtype":"compact_boundary"}'; } > "$F/transcript.jsonl"
R="$F/repo"; mkdir -p "$R"; cd "$R"
export GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@t GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@t
day() { export GIT_AUTHOR_DATE="@$(( $(date +%s) - $1 * 86400 )) +0000" GIT_COMMITTER_DATE="@$(( $(date +%s) - $1 * 86400 )) +0000"; }
git init -q -b main . 2>/dev/null || { git init -q .; git checkout -q -b main; }
echo base > a.txt; echo '{}' > package.json; git add .; day 10; git commit -qm base
git checkout -qb feat/widgets; echo 'feature side' > a.txt; day 9; git commit -qam feature
git checkout -q main; echo 'main side' > a.txt; day 8; git commit -qam 'main change'
for i in $(seq 0 10); do echo $i > m$i.txt; git add .; day 7; git commit -qm m$i; done
git checkout -q feat/widgets
echo x > stash.txt; git add stash.txt; git stash -q
i=0; : > a.txt; while [ $i -lt 350 ]; do echo "line $i" >> a.txt; i=$((i + 1)); done
echo SECRET=1 > .env
`;

// --- platform runners ----------------------------------------------------
const work = mkdtempSync(join(tmpdir(), 'claudefy-diff-'));
const tmpInRepo = join(repo, 'test', 'statusline', '.tmp');
mkdirSync(tmpInRepo, { recursive: true });
let P;   // { repo, fixture, oldScript, newScript, run(script, json), cleanup? }

function baseline(path, fromInstaller) {
  try { return git('show', `${rev}:${path}`); }
  catch {
    if (!fromInstaller) throw new Error(`${path} not found at ${rev}`);
    const inst = git('show', `${rev}:windows/Install-Claudefy.ps1`);
    return inst.match(/\$STATUSLINE_PS1 = @'\r?\n([\s\S]*?)\r?\n'@\r?\n/)[1] + '\n';
  }
}

if (platform === 'windows') {
  const oldScript = join(work, 'old.ps1');
  writeFileSync(oldScript, baseline('windows/lib/statusline-command.ps1', true), 'utf8');
  writeFileSync(join(work, 'setup.sh'), SETUP);
  // Git's own bash, found from git itself: a bare "bash" on Windows can be
  // System32's WSL launcher (it is on GitHub's runners), which isn't Git Bash.
  const gitRoot = join(git('--exec-path').trim(), '..', '..', '..');
  const gitBash = [join(gitRoot, 'bin', 'bash.exe'), join(gitRoot, 'usr', 'bin', 'bash.exe')].find(p => existsSync(p)) || 'bash';
  execFileSync(gitBash, [join(work, 'setup.sh'), join(work, 'fx').replace(/\\/g, '/')], { stdio: 'ignore' });
  P = {
    repo, fixture: join(work, 'fx'), oldScript, newScript: join(repo, 'windows', 'lib', 'statusline-command.ps1'),
    run: (script, json) => spawnSync('pwsh', ['-NoProfile', '-File', script], {
      input: json, cwd: repo, encoding: 'utf8', env: { ...process.env, CLAUDEFY_STYLE: 'classic' } }),
  };
} else {
  const dir = platform === 'macos' ? 'MACOS' : 'Linux';
  // the old script goes inside the repo so both environments can reach it
  writeFileSync(join(tmpInRepo, 'old.sh'), baseline(`${dir}/lib/statusline-command.sh`));
  writeFileSync(join(tmpInRepo, 'setup.sh'), SETUP);
  const b = bashSession(platform, repo);
  const fx = b.native ? join(work, 'fx') : `/tmp/cf-diff-${process.pid}`;
  const s = b.run(['bash', 'test/statusline/.tmp/setup.sh', fx]);
  if (s.status !== 0) throw new Error('fixture setup failed: ' + s.stderr);
  P = {
    repo: b.repo, fixture: fx, oldScript: 'test/statusline/.tmp/old.sh', newScript: `${dir}/lib/statusline-command.sh`,
    run: (script, json) => b.run(['bash', script], json, { CLAUDEFY_STYLE: 'classic' }),
    cleanup: () => { if (!b.native) b.run(['rm', '-rf', fx]); b.cleanup(); },
  };
}

const sep = platform === 'windows' ? '\\' : '/';
const tx = P.fixture + sep + 'transcript.jsonl';
const gr = P.fixture + sep + 'repo';
// Reset times sit mid-minute / mid-day, never on a rounding boundary: WSL and
// container clocks drift a few seconds from the host, and a boundary value
// can round differently between the two back-to-back runs.
const now = Math.floor(Date.now() / 1000);
const base = (id, extra, dir = P.repo) => ({
  session_id: `classic-diff-${platform}-${id}-${process.pid}`, transcript_path: tx, cwd: dir,
  model: { id: 'claude-opus-5-5', display_name: 'Opus 5.5' },
  workspace: { current_dir: dir, project_dir: dir, added_dirs: [] },
  version: '2.1.333', ...extra,
});
const FIXTURES = {
  minimal: base('minimal', {}),
  calm: base('calm', {
    permission_mode: 'default',
    cost: { total_cost_usd: 0.52, total_duration_ms: 240000, total_lines_added: 3, total_lines_removed: 1 },
    context_window: { total_input_tokens: 49954, total_output_tokens: 8, context_window_size: 1000000, used_percentage: 5, remaining_percentage: 95 },
    rate_limits: { five_hour: { used_percentage: 22, resets_at: now + 156 * 60 + 30 }, seven_day: { used_percentage: 41, resets_at: now + 3 * 86400 - 3600 } },
  }),
  busy: base('busy', {
    permission_mode: 'acceptEdits',
    cost: { total_cost_usd: 4.87, total_duration_ms: 2820000, total_lines_added: 412, total_lines_removed: 87 },
    context_window: { total_input_tokens: 640000, total_output_tokens: 2400, context_window_size: 1000000, used_percentage: 64, remaining_percentage: 36 },
    rate_limits: { five_hour: { used_percentage: 58, resets_at: now + 195 * 60 + 30 }, seven_day: { used_percentage: 63, resets_at: now + 3 * 86400 - 3600 } },
  }),
  critical: base('critical', {
    permission_mode: 'bypassPermissions',
    cost: { total_cost_usd: 12.4, total_duration_ms: 4560000, total_lines_added: 1204, total_lines_removed: 310 },
    context_window: { total_input_tokens: 880000, total_output_tokens: 3100, context_window_size: 1000000, used_percentage: 88, remaining_percentage: 12 },
    rate_limits: { five_hour: { used_percentage: 91, resets_at: now + 23 * 60 + 30 }, seven_day: { used_percentage: 77, resets_at: now + 2 * 86400 - 3600 } },
  }),
  plan: base('plan', { permission_mode: 'plan', cost: { total_cost_usd: 0 } }),
  widgets: base('widgets', {
    cost: { total_cost_usd: 1.5, total_duration_ms: 900000 },
    context_window: { remaining_percentage: 55 },
    rate_limits: { five_hour: { used_percentage: 75, resets_at: now + 40 * 60 + 30 } },
  }, gr),
};

// The CPU/RAM sample is cached for 8s, so a back-to-back pair almost always
// reads the same one; a rare straddle shows up as a CPU-only diff — just rerun.
// Commit age in the first few minutes is the same kind of race: CI checks out
// the PR merge commit seconds before this runs, and the two scripts then see
// 13s vs 17s (or 89s vs 2m, git's 90s threshold). Hours and up stay compared.
const mask = s => s
  .replace(/\d\d:\d\d ICT/g, 'HH:MM ICT')
  .replace(/(CPU|RAM):\d+%/g, '$1:N%')
  .replace(/\u{F1DA} (?:\d+s|[1-3]m)/gu, '\u{F1DA} N')
  .replace(/Claudefy v\d+\.\d+\.\d+/g, 'Claudefy vX');   // a version bump is not a regression

let failed = 0;
console.log(`classic-diff on ${platform}, against ${rev}`);
try {
  for (const [name, fx] of Object.entries(FIXTURES)) {
    const json = JSON.stringify(fx);
    const ra = P.run(P.oldScript, json), rb = P.run(P.newScript, json);
    const a = mask(ra.stdout || ''), b = mask(rb.stdout || '');
    if (SHOW) console.log(b.replace(/\x1b\[[0-9;]*m/g, '').replace(/^/gm, '        '));
    if ((rb.stderr || '').trim()) { failed++; console.log(`  FAIL  ${name}: new script wrote to stderr\n        ${rb.stderr.trim().slice(0, 300)}`); continue; }
    if (a === b && a.length > 0) { console.log(`  ok    ${name}`); continue; }
    failed++;
    console.log(`  FAIL  ${name}${a.length ? '' : ' (baseline printed nothing)'}`);
    const al = a.split('\n'), bl = b.split('\n');
    for (let i = 0; i < Math.max(al.length, bl.length); i++) {
      if (al[i] !== bl[i]) console.log(`    line ${i + 1}\n      old: ${JSON.stringify(al[i])}\n      new: ${JSON.stringify(bl[i])}`);
    }
  }
} finally {
  P.cleanup?.();
  rmSync(work, { recursive: true, force: true });
  rmSync(tmpInRepo, { recursive: true, force: true });
}
console.log(failed ? `\n${failed} fixture(s) differ from ${rev}` : `\nClassic output identical to ${rev}`);
process.exit(failed ? 1 : 0);
