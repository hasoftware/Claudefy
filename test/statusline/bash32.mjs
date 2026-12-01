// Run the macOS status line under bash 3.2 (the official bash:3.2 image —
// the same bash macOS ships) from a Windows test run.
//
// The container is Alpine with GNU coreutils, so the BSD forms of date/stat
// the macOS script uses would fail. Two small shims translate exactly those
// forms, so the script runs its real code paths. macOS-only probes (top,
// vm_stat, sysctl, pmset) simply come back empty, for old and new alike.

import { execFileSync, spawnSync } from 'node:child_process';

const STAT = `#!/bin/sh
# BSD stat -> GNU stat, only the forms Claudefy uses
if [ "$1" = "-f" ] && [ "$2" = "%m" ]; then shift 2; exec /bin/stat -c %Y "$@"; fi
if [ "$1" = "-f" ] && [ "$2" = "%Sm" ] && [ "$3" = "-t" ]; then
  shift 4; for f in "$@"; do /bin/stat -c %y "$f" | cut -c1-10; done; exit 0
fi
exec /bin/stat "$@"
`;
const DATE = `#!/bin/sh
# BSD date -> GNU date, only the forms Claudefy uses
u=""; [ "$1" = "-u" ] && { u="-u"; shift; }
case "$1" in
  -r)     e=$2; shift 2; exec /bin/date $u -d "@$e" "$@" ;;
  -v+7H)  shift; exec /bin/date $u -d "+7 hours" "$@" ;;
  -v-*d)  n=\${1#-v-}; n=\${n%d}; shift; exec /bin/date $u -d "-$n day" "$@" ;;
  -j)     shift; [ "$1" = "-f" ] && shift 2; s=$1; shift; exec /bin/date $u -d "$s" "$@" ;;
esac
exec /bin/date $u "$@"
`;

export function bash32Session(repoWin) {
  const name = `cf-bash32-${process.pid}-${Date.now() % 100000}`;
  execFileSync('docker', ['run', '-d', '--name', name, '-v', `${repoWin}:/w`, '-w', '/w', 'bash:3.2', 'sleep', '1200'], { stdio: 'ignore' });
  execFileSync('docker', ['exec', name, 'sh', '-c', 'apk add -q --no-progress jq git coreutils >/dev/null 2>&1 && mkdir -p /opt/bsd'], { stdio: 'ignore' });
  for (const [file, body] of [['stat', STAT], ['date', DATE]]) {
    spawnSync('docker', ['exec', '-i', name, 'sh', '-c', `cat > /opt/bsd/${file} && chmod +x /opt/bsd/${file}`], { input: body });
  }
  const run = (args, input, env = {}) => spawnSync('docker',
    ['exec', '-i', name, 'env', 'PATH=/opt/bsd:/usr/local/bin:/usr/bin:/bin',
      ...Object.entries(env).map(([k, v]) => `${k}=${v}`), ...args],
    { input, encoding: 'utf8' });
  return { repo: '/w', run, cleanup: () => spawnSync('docker', ['rm', '-f', name], { stdio: 'ignore' }) };
}
