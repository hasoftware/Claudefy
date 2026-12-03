#!/usr/bin/env bash
# End-to-end check of the bash installers' style step (Linux or macOS), in a
# throwaway HOME.
# Runs four installs in a row: fresh (asks), re-run (keeps), upgrade from 1.5.x
# (classic, no question) and --style (overrides). A stub `claude` satisfies the
# pre-flight check; fonts, MCP and DevRadar are skipped.
#
#   bash test/statusline/installer-bash.sh [Linux|MACOS]   (needs jq on PATH)
set -u
REPO=$(cd "$(dirname "$0")/../.." && pwd)
DIR=${1:-Linux}   # Linux or MACOS
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT
mkdir -p "$T/bin" "$T/home"
printf '#!/bin/sh\nexit 0\n' > "$T/bin/claude"; chmod +x "$T/bin/claude"
export HOME="$T/home" PATH="$T/bin:$PATH"
fail=0
style() { jq -r '.style' "$HOME/.claude/claudefy.json" 2>/dev/null; }
expect() { # label want got
  if [ "$2" = "$3" ]; then echo "  ok    $1 ($3)"; else echo "  FAIL  $1: want $2, got $3"; fail=1; fi
}
inst() { bash "$REPO/$DIR/install-claudefy.sh" --skip-font --skip-mcp --skip-devradar "$@" 2>&1; }

echo "installer ($DIR)"
out=$(printf 'y\n4\n' | inst)
expect "fresh install asks, picks 4" editor "$(style)"
echo "$out" | grep -q 'Pick a look' || { echo "  FAIL  fresh install did not show the picker"; fail=1; }
for f in statusline-command.sh statusline-render.sh notify-stop.sh set-title.sh; do
  [ -f "$HOME/.claude/$f" ] || { echo "  FAIL  $f not installed"; fail=1; }
done

out=$(printf 'y\n' | inst)
expect "re-run keeps the style" editor "$(style)"
echo "$out" | grep -q 'editor (kept)' || { echo "  FAIL  re-run did not report kept"; fail=1; }

rm -f "$HOME/.claude/claudefy.json"
out=$(printf 'y\n' | inst)
expect "upgrade from 1.5.x keeps classic" classic "$(style)"
echo "$out" | grep -q 'New: 4 more styles' || { echo "  FAIL  upgrade did not mention the new styles"; fail=1; }

printf '{"style":"quiet","other":1}\n' > "$HOME/.claude/claudefy.json"
printf 'y\n' | inst --style capsules >/dev/null
expect "--style overrides" capsules "$(style)"
expect "other keys survive" 1 "$(jq -r '.other' "$HOME/.claude/claudefy.json")"

printf 'y\n' | inst --style=gauges >/dev/null
expect "--style=NAME form" gauges "$(style)"

inst --style neon >/dev/null; rc=$?
expect "unknown style is refused" 1 "$rc"

# the installed status line renders the configured style from real JSON
o=$(echo '{"session_id":"t","cwd":"/tmp","model":{"display_name":"Opus 5.5"},"context_window":{"remaining_percentage":70,"used_percentage":30}}' \
     | COLUMNS=100 bash "$HOME/.claude/statusline-command.sh")
echo "$o" | grep -q $'\xe2\x94\x81' && echo "  ok    installed status line draws gauges" || { echo "  FAIL  installed status line did not draw gauges"; fail=1; }

[ $fail = 0 ] && echo "all installer checks passed" || echo "installer checks FAILED"
exit $fail
