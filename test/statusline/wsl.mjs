// Run the Linux status line under WSL (Ubuntu-24.04) from a Windows test run.
// The status line needs jq; rather than install anything, fetch Ubuntu's own
// package with `apt-get download` (no sudo) and unpack it into /tmp. WSL may
// clear /tmp when the distro restarts, so this re-provisions whenever needed.

import { execFileSync, spawnSync } from 'node:child_process';

export const DISTRO = 'Ubuntu-24.04';
const JQ = '/tmp/cf-jq/bin/jq';
const PROVISION = String.raw`
set -e
[ -x ${JQ} ] && exit 0
mkdir -p /tmp/cf-jq/deb /tmp/cf-jq/bin && cd /tmp/cf-jq/deb
apt-get download jq libjq1 libonig5 >/dev/null 2>&1
for d in *.deb; do dpkg-deb -x "$d" /tmp/cf-jq/root; done
printf '%s\n' '#!/bin/sh' 'LD_LIBRARY_PATH=/tmp/cf-jq/root/usr/lib/x86_64-linux-gnu exec /tmp/cf-jq/root/usr/bin/jq "$@"' > ${JQ}
chmod +x ${JQ}
`;

export function wslSession(repoWin) {
  const repo = execFileSync('wsl.exe', ['-d', DISTRO, 'wslpath', '-a', repoWin.replace(/\\/g, '/')], { encoding: 'utf8' }).trim();
  // --exec, not "--": the latter goes through the distro's shell, which expands
  // every $var in the arguments before our own bash ever sees them.
  const run = (args, input, env = {}) => spawnSync('wsl.exe',
    ['-d', DISTRO, '--cd', repo, '--exec', 'env', 'PATH=/tmp/cf-jq/bin:/usr/local/bin:/usr/bin:/bin',
      ...Object.entries(env).map(([k, v]) => `${k}=${v}`), ...args],
    { input, encoding: 'utf8' });
  const p = run(['bash', '-c', PROVISION]);
  if (p.status !== 0) throw new Error('could not provision jq in WSL: ' + p.stderr);
  return { repo, run };
}
