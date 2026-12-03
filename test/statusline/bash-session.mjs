// One way to run a bash status line, whatever the host:
//   on Linux or macOS   bash, natively (CI runs these on real ubuntu/macos runners)
//   on Windows, linux   bash 5 in WSL (wsl.mjs)
//   on Windows, macos   bash 3.2 in a container with BSD date/stat shims (bash32.mjs)
// Each session: { repo, native, run(args, input, env) -> spawnSync result, cleanup() }.

import { spawnSync } from 'node:child_process';
import { wslSession } from './wsl.mjs';
import { bash32Session } from './bash32.mjs';

export const hostPlatform = process.platform === 'darwin' ? 'macos' : process.platform === 'linux' ? 'linux' : 'windows';

export function bashSession(platform, repo) {
  if (process.platform !== 'win32') {
    return {
      repo, native: true, cleanup: () => {},
      run: (args, input, env = {}) => spawnSync(args[0], args.slice(1), { cwd: repo, input, encoding: 'utf8', env: { ...process.env, ...env } }),
    };
  }
  if (platform === 'linux') { const w = wslSession(repo); return { ...w, native: false, cleanup: () => {} }; }
  return { ...bash32Session(repo), native: false };
}
