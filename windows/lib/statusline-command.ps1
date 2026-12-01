# Claudefy status line for Claude Code (Windows).
#
# Claude Code pipes session JSON on stdin and shows whatever this prints.
# The look comes from "style" in ~/.claude/claudefy.json (or CLAUDEFY_STYLE):
# classic | quiet | gauges | editor | capsules.
#
#   -Preview <style|all>   render sample data instead of reading stdin
#   -Scenario calm|busy|critical   which sample (default busy)
#   -Cols <n>              width to fit (default: $env:COLUMNS, else the console)
#   -Pick                  show every style on a sample session, ask, save the choice
param(
  [string]$Preview = '',
  [string]$Scenario = 'busy',
  [int]$Cols = 0,
  [switch]$Pick
)

$ErrorActionPreference = 'SilentlyContinue'
# Claude Code sends UTF-8. Left alone, pwsh decodes stdin with the OEM code page
# (IBM437), so any non-ASCII path — a folder named "Dự án" — came through as
# mojibake and every git / DevRadar call ran against a directory that doesn't exist.
[Console]::InputEncoding  = [System.Text.UTF8Encoding]::new($false)
[Console]::OutputEncoding = [System.Text.UTF8Encoding]::new($false)
$OutputEncoding           = [System.Text.UTF8Encoding]::new($false)

$e = [char]27
$NF_FOLDER   = [char]0xF07B
$NF_GIT      = [char]0xE725
$NF_CHIP     = [char]0xF2DB
$NF_BRAIN    = [char]0xF06E
$NF_TIMER    = [char]0xF252
$NF_CAL      = [char]0xF073
$NF_STAR     = [char]0xF005
$NF_HASH     = [char]0xF292
$NF_USD      = [char]0xF155
$NF_PEN      = [char]0xF040
$NF_CLOCK    = [char]0xF017
$NF_HISTORY  = [char]0xF1DA
$NF_STASH    = [char]0x21A9
$NF_PR       = [char]0xF407
$NF_NODE     = [char]0xE718
$NF_PYTHON   = [char]0xE235
$NF_RUST     = [char]0xE7A8
$NF_GO       = [char]0xE626
$NF_DOTNET   = [char]0xE77F
$NF_JAVA     = [char]0xE738
$NF_RUBY     = [char]0xE739
$NF_FLUTTER  = [char]0xE28E
$NF_CODE     = [char]0xF121
$NF_CUBE     = [char]0xF1B2
$NF_PIE      = [char]0xF200
$NF_ARROW    = [char]0xE0B0
$NF_BATT     = [char]0xF240
$NF_DOCKER   = [char]0xF308
$NF_GLOBE    = [char]0xF0AC
$NF_SEARCH   = [char]0xF002
$NF_MOON     = [char]0xF186
$NF_TROPHY   = [char]0xF091
$NF_BOMB     = [char]0xF1E2
$NF_CPU      = [char]0xF0E4
$NF_RAM      = [char]0xF233

function BgUsed([double]$pct, [int]$goodColor = 22) {
  if ($pct -ge 80) { return 88 }
  if ($pct -ge 50) { return 130 }
  return $goodColor
}
function BgRemaining([double]$pct, [int]$goodColor = 22) {
  if ($pct -le 20) { return 88 }
  if ($pct -le 50) { return 130 }
  return $goodColor
}
function ToHanoi($val) {
  if ($null -eq $val) { return $null }
  try {
    $utc = $null
    if ($val -is [long] -or $val -is [int] -or $val -is [double] -or $val -is [decimal]) {
      $utc = [DateTimeOffset]::FromUnixTimeSeconds([long]$val).UtcDateTime
    } else {
      $s = "$val"
      $epoch = 0L
      if ([long]::TryParse($s, [ref]$epoch)) {
        $utc = [DateTimeOffset]::FromUnixTimeSeconds($epoch).UtcDateTime
      } else {
        $utc = [datetime]::Parse($s, $null, [System.Globalization.DateTimeStyles]::AdjustToUniversal -bor [System.Globalization.DateTimeStyles]::AssumeUniversal)
      }
    }
    return $utc.AddHours(7).ToString('HH:mm')
  } catch { return $null }
}

function RenderPowerline($segs) {
  if ($segs.Count -eq 0) { return "" }
  $sb = New-Object System.Text.StringBuilder
  $prevBg = $null
  foreach ($s in $segs) {
    if ($null -ne $prevBg) {
      [void]$sb.Append("$e[38;5;${prevBg};48;5;$($s.bg)m${NF_ARROW}")
    }
    [void]$sb.Append("$e[48;5;$($s.bg);38;5;$($s.fg)m$($s.text)")
    $prevBg = $s.bg
  }
  [void]$sb.Append("$e[0m$e[38;5;${prevBg}m${NF_ARROW}$e[0m")
  return $sb.ToString()
}

# ===========================================================================
# RENDERING
#
# Collection (further down) fills one model, $M, and draws nothing. This
# section turns a model into lines:
#   Render-Classic   the 1.5.x powerline look, byte for byte
#   Build-Items      one item list shared by every other style; a style only
#                    decides how an item is drawn and which line it sits on
# -Preview feeds the same renderers a sample model (Get-SampleModel) — that is
# how the installer and the menu show the styles before you choose one.
# ===========================================================================
$CLAUDEFY_VER = '1.6.0'
$STYLES = @('classic', 'quiet', 'gauges', 'editor', 'capsules')

$NF_CHECK   = [char]0xF00C
$NF_SPIN    = [char]0xF110
$NF_CROSS   = [char]0xF00D
$NF_WARN    = [char]0xF071
$NF_DB      = [char]0xF1C0
$NF_FIRE    = [char]0xF06D
$NF_SNOW    = [char]0xF2DC
$NF_TREE    = [char]0xF1BB
$NF_UPDATE  = [char]0xF062
$NF_SWAP    = [char]0xF0EC
$NF_MONEY   = [char]0xF0D6
$NF_COMMENT = [char]0xF075
$NF_RECYCLE = [char]0x267B
$NF_SIGMA   = [char]0x03A3
$NF_ARROWL  = [char]0xE0B2
$NF_CAPL    = [char]0xE0B6
$NF_CAPR    = [char]0xE0B4

# --- Classic -----------------------------------------------------------------
function Render-Classic($M) {
  $line1 = @()
  $line1 += @{ bg = 24; fg = 15; text = " $NF_FOLDER $($M['dir']) " }
  if ($M['branch']) {
    $gtxt = "$NF_GIT $($M['branch'])"
    if ($M['dirty'] -gt 0) { $gtxt += " " + [char]0x25CF + "$($M['dirty'])" } else { $gtxt += " " + [char]0x25CB }
    if ($M['ahead']  -gt 0) { $gtxt += " " + [char]0x2191 + "$($M['ahead'])" }
    if ($M['behind'] -gt 0) { $gtxt += " " + [char]0x2193 + "$($M['behind'])" }
    $gbg = 28
    if ($M['dirty'] -gt 0)  { $gbg = 130 }
    if ($M['behind'] -gt 0) { $gbg = 88 }
    # editing directly on main/master -> red alert
    if (($M['branch'] -eq 'main' -or $M['branch'] -eq 'master') -and $M['dirty'] -gt 0) { $gbg = 88 }
    $line1 += @{ bg = $gbg; fg = 15; text = " $gtxt " }
    if ($M['stash'] -gt 0) { $line1 += @{ bg = 53; fg = 15; text = " $NF_STASH $($M['stash']) " } }
    if ($M['commitAge'])   { $line1 += @{ bg = 240; fg = 15; text = " $NF_HISTORY $($M['commitAge']) " } }
  }
  if ($M['runtime']) { $line1 += @{ bg = 24; fg = 15; text = " $($M['runtime']['icon']) $($M['runtime']['name']) " } }
  if ($M['pr']) {
    $ic = [char]0x25CB; $pbg = 240
    switch ($M['pr']['status']) {
      'fail'    { $ic = [char]0x2717; $pbg = 88 }
      'pending' { $ic = [char]0x231B; $pbg = 130 }
      'pass'    { $ic = [char]0x2713; $pbg = 22 }
    }
    $line1 += @{ bg = $pbg; fg = 15; text = " $NF_PR #$($M['pr']['number']) $ic " }
  }
  if ($M['battery']) {
    $bb = 240
    if ($M['battery']['pct'] -le 50) { $bb = 130 }
    if ($M['battery']['pct'] -le 20) { $bb = 88 }
    $line1 += @{ bg = $bb; fg = 15; text = " $NF_BATT $($M['battery']['pct'])% " }
  }
  if ($M['docker'] -gt 0) { $line1 += @{ bg = 25; fg = 15; text = " $NF_DOCKER $($M['docker']) " } }
  if ($M['server'])       { $line1 += @{ bg = 29; fg = 15; text = " $NF_GLOBE :$($M['server']) " } }
  if ($M['perm'] -eq 'bypassPermissions') { $line1 += @{ bg = 88;  fg = 15; text = " $([char]0x26A0) YOLO " } }
  elseif ($M['perm'] -eq 'plan')          { $line1 += @{ bg = 61;  fg = 15; text = " $NF_PEN Plan " } }
  elseif ($M['perm'] -eq 'acceptEdits')   { $line1 += @{ bg = 130; fg = 0;  text = " $NF_PEN AutoEdit " } }
  $line1 += @{ bg = 208; fg = 0; text = " $NF_CHIP $($M['model']) " }
  $timeStr = "$($M['clock']) ICT"
  if ($M['dur']) { $timeStr += " ($($M['dur']))" }
  $line1 += @{ bg = 236; fg = 15; text = " $NF_CLOCK $timeStr " }
  if ($M['update'])  { $line1 += @{ bg = 166; fg = 15; text = " $([char]0x2B06) v$($M['update']) " } }
  if ($M['envWarn']) { $line1 += @{ bg = 88; fg = 15; text = " $([char]0x26A0) .env " } }

  $line2 = @()
  if ($null -ne $M['ctxLeft']) {
    $line2 += @{ bg = (BgRemaining $M['ctxLeft'] 29); fg = 15; text = (" $NF_BRAIN Context: {0:N0}% " -f $M['ctxLeft']) }
  }
  if ($null -ne $M['fh']) {
    $bg = BgUsed $M['fh'] 22
    $txt = " $NF_TIMER 5h: {0:N0}%" -f $M['fh']
    if ($null -ne $M['fhRemS'] -and $M['fhRemS'] -gt 0 -and $M['fhRemS'] -le 18000) {
      # quota pace: burning faster than the 5h window elapses
      $elapsedPct = (18000 - $M['fhRemS']) * 100 / 18000
      if ($M['fh'] -gt ($elapsedPct + 15)) {
        if ($bg -eq 22) { $bg = 130 }
        $txt += [char]0x2191
      }
      # countdown to reset once quota is high
      if ($M['fh'] -ge 70) { $txt += " (-$([math]::Floor($M['fhRemS'] / 60))m)" }
    }
    if ($M['fhReset']) { $txt += " " + [char]0x2192 + "$($M['fhReset'])" }
    $txt += " "
    $line2 += @{ bg = $bg; fg = 15; text = $txt }
  }
  if ($null -ne $M['sd']) {
    $line2 += @{ bg = (BgUsed $M['sd'] 28); fg = 15; text = (" $NF_CAL $($M['sdLabel']): {0:N0}% " -f $M['sd']) }
  }
  if ($M['sonnet'] -eq 2)     { $line2 += @{ bg = 88; fg = 15; text = " $([char]0x2192)Sonnet! " } }
  elseif ($M['sonnet'] -eq 1) { $line2 += @{ bg = 58; fg = 15; text = " $([char]0x2192)Sonnet? " } }
  if ($null -ne $M['cost']) {
    $ctxt = " $NF_USD `$" + ("{0:N2}" -f $M['cost'])
    if ($null -ne $M['rate']) { $ctxt += " (`$" + ("{0:N1}" -f $M['rate']) + "/h)" }
    $line2 += @{ bg = 94; fg = 15; text = "$ctxt " }
  }
  if ($null -ne $M['linesAdd']) { $line2 += @{ bg = 22; fg = 15; text = " $NF_PEN +$($M['linesAdd']) -$($M['linesRem']) " } }
  if ($null -ne $M['tok']) {
    $t = $M['tok']
    $human = if ($t -ge 1e6) { ("{0:N1}M" -f ($t/1e6)) }
             elseif ($t -ge 1e3) { ("{0:N1}k" -f ($t/1e3)) }
             else { ("{0:N0}" -f $t) }
    $line2 += @{ bg = 24; fg = 15; text = " $NF_HASH $human " }
  }
  if ($M['turns'] -gt 0) {
    $ttxt = " $NF_COMMENT $($M['turns']) turns"
    if ($null -ne $M['turnsPerH']) { $ttxt += " ($($M['turnsPerH'])/h)" }
    $line2 += @{ bg = 24; fg = 15; text = "$ttxt " }
    if ($null -ne $M['compactIn']) {
      $fb = if ($M['compactIn'] -le 5) { 88 } else { 130 }
      $line2 += @{ bg = $fb; fg = 15; text = " $([char]0x231B) ~$($M['compactIn']) turns$([char]0x2192)compact " }
    }
  }
  if ($M['phase'] -eq 'build')       { $line2 += @{ bg = 22; fg = 15; text = " $NF_PEN build " } }
  elseif ($M['phase'] -eq 'explore') { $line2 += @{ bg = 24; fg = 15; text = " $NF_SEARCH explore " } }
  if ($M['compactCount'] -gt 0) { $line2 += @{ bg = 58; fg = 15; text = " $NF_RECYCLE $($M['compactCount'])x " } }
  if ($null -ne $M['idleMin'])  { $line2 += @{ bg = 240; fg = 15; text = " $NF_MOON idle $($M['idleMin'])m " } }

  $line3 = @()
  if ($null -ne $M['pile']) {
    $ub = if ($M['pile'] -ge 800) { 88 } else { 130 }
    $line3 += @{ bg = $ub; fg = 15; text = " $([char]0x26A0) $($M['pile']) uncommitted " }
  }
  if ($M['branchAge']) { $line3 += @{ bg = 64; fg = 15; text = " $NF_GIT $($M['branchAge']['days'])d $([char]0x2193)$($M['branchAge']['behind']) " } }
  if ($M['conflict'])  { $line3 += @{ bg = 88; fg = 15; text = " $NF_BOMB merge conflicts " } }
  if ($M['fw'])        { $line3 += @{ bg = 60; fg = 15; text = " $NF_CUBE $($M['fw']) " } }
  if ($null -ne $M['loc']) {
    $l = $M['loc']
    $locStr = if ($l -ge 1e6) { "{0:N1}M" -f ($l/1e6) }
              elseif ($l -ge 1e3) { "{0:N1}k" -f ($l/1e3) }
              else { "$l" }
    $line3 += @{ bg = 23; fg = 15; text = " $NF_CODE $locStr Lines " }
  }
  if ($null -ne $M['codePct']) { $line3 += @{ bg = 25; fg = 15; text = " $NF_PIE $($M['codePct'])% code " } }

  $line4 = @()
  if ($M['tokToday'] -gt 0) {
    $c = $M['tokToday']
    $ch = if ($c -ge 1e6) { "{0:N1}M" -f ($c/1e6) }
          elseif ($c -ge 1e3) { "{0:N1}k" -f ($c/1e3) }
          else { "$c" }
    $line4 += @{ bg = 94; fg = 15; text = " $NF_SIGMA $ch out today " }
  }
  if ($M['streak'] -ge 2)  { $line4 += @{ bg = 58; fg = 15; text = " $NF_TROPHY $($M['streak'])d streak " } }
  if ($null -ne $M['cpu']) { $line4 += @{ bg = (BgUsed $M['cpu'] 22); fg = 15; text = " $NF_CPU CPU:$($M['cpu'])% " } }
  if ($null -ne $M['ram']) { $line4 += @{ bg = (BgUsed $M['ram'] 24); fg = 15; text = " $NF_RAM RAM:$($M['ram'])% " } }
  $line4 += @{ bg = 237; fg = 75;  text = " Claudefy v$($M['version']) " }
  $line4 += @{ bg = 237; fg = 208; text = " Author: HoangAnhDev " }

  $out = @((RenderPowerline $line1), (RenderPowerline $line2))
  if ($line3.Count -gt 0) { $out += (RenderPowerline $line3) }
  $out += (RenderPowerline $line4)
  , $out
}

# --- Shared by the modern styles ---------------------------------------------
# Item text carries inline marks so each style can colour it its own way:
#   [char]1 dim    [char]2 back to the value colour    [char]3 good (green)
$MK_D = [string][char]1; $MK_V = [string][char]2; $MK_G = [string][char]3

# One Half Dark — the truecolor styles are tuned to sit on the default theme.
$PAL = @{
  text = '#DCDFE4'; dim = '#7F848E'; faint = '#3E4451'; bg = '#282C34'
  green = '#98C379'; yellow = '#E5C07B'; red = '#E06C75'; blue = '#61AFEF'
  cyan = '#56B6C2'; purple = '#C678DD'; grey = '#5C6370'
  band = '#353B45'; bandDim = '#8B929E'; capsDim = '#9AA1AD'
}
function Hex3([string]$h) { @([Convert]::ToInt32($h.Substring(1, 2), 16), [Convert]::ToInt32($h.Substring(3, 2), 16), [Convert]::ToInt32($h.Substring(5, 2), 16)) }
# A render asks for the same dozen colours hundreds of times; build each escape once.
$HEXC = @{}
function FgHex([string]$h) {
  $v = $HEXC["f$h"]
  if ($null -eq $v) { $c = Hex3 $h; $v = "$e[38;2;$($c[0]);$($c[1]);$($c[2])m"; $HEXC["f$h"] = $v }
  $v
}
function BgHex([string]$h) {
  $v = $HEXC["b$h"]
  if ($null -eq $v) { $c = Hex3 $h; $v = "$e[48;2;$($c[0]);$($c[1]);$($c[2])m"; $HEXC["b$h"] = $v }
  $v
}
function Vis([string]$s) { ($s -replace "$e\[[0-9;]*m", '' -replace '[\x01-\x03]', '').Length }
function Marks([string]$t, [string]$dim, [string]$val, [string]$ok) { $t.Replace($MK_D, $dim).Replace($MK_V, $val).Replace($MK_G, $ok) }
function LvUsed($p) { if ($null -eq $p) { 0 } elseif ($p -ge 80) { 2 } elseif ($p -ge 50) { 1 } else { 0 } }
function ShortName([string]$s, [int]$max = 14) { if ($s.Length -le $max) { $s } else { $s.Substring(0, $max - 1) + [char]0x2026 } }
function Money([double]$v) { '$' + ('{0:N2}' -f $v) }
function Human([double]$n) {
  $s = if ($n -ge 1e6) { '{0:N1}M' -f ($n / 1e6) } elseif ($n -ge 1e3) { '{0:N1}k' -f ($n / 1e3) } else { '{0:N0}' -f $n }
  $s -replace '[.,]0(?=[kM]$)', ''   # 880.0k -> 880k
}
function NewList { , [System.Collections.Generic.List[object]]::new() }
# l = 0 fine / 1 look at it / 2 act now. Anything in a warning state is
# promoted so it is the last thing dropped when the line runs out of room.
function I([hashtable]$h) {
  if (-not $h['l']) { $h['l'] = 0 }
  if (-not $h['s']) { $h['s'] = $h['t'] }
  $h['p'] = $h['p'] + 40 * $h['l']
  $h
}

# Every widget, as one list. L/R = left/right side, 1/2/3 = line:
# 1 where you are, 2 how much runway is left, 3 everything else.
function Build-Items($M) {
  $B = @{ L1 = (NewList); R1 = (NewList); L2 = (NewList); R2 = (NewList); L3 = (NewList); R3 = (NewList) }
  $D = $MK_D; $V = $MK_V; $G = $MK_G

  $B['L1'].Add((I @{ k = 'dir'; g = 'where'; p = 100; i = $NF_FOLDER; t = $M['dir']; s = (ShortName $M['dir'] 16) }))
  if ($M['worktree']) { $B['L1'].Add((I @{ k = 'worktree'; g = 'git'; p = 45; i = $NF_TREE; t = $M['worktree']; s = (ShortName $M['worktree'] 10) })) }
  if ($M['branch']) {
    $onMain = $M['branch'] -eq 'main' -or $M['branch'] -eq 'master'
    $l = if ($M['dirty'] -gt 0 -and $onMain) { 2 } elseif ($M['dirty'] -gt 0 -or $M['behind'] -gt 0) { 1 } else { 0 }
    $state = if ($M['dirty'] -gt 0) { " ~$($M['dirty'])" } else { " $G$NF_CHECK$V" }
    $ab = ''
    if ($M['ahead'] -gt 0)  { $ab += " $D$([char]0x2191)$($M['ahead'])$V" }
    if ($M['behind'] -gt 0) { $ab += " $([char]0x2193)$($M['behind'])" }
    $B['L1'].Add((I @{ k = 'git'; g = 'git'; p = 99; l = $l; i = $NF_GIT; t = "$($M['branch'])$state$ab"; s = "$(ShortName $M['branch'] 12)$state" }))
    if ($M['stash'] -gt 0) { $B['L1'].Add((I @{ k = 'stash'; g = 'git'; p = 22; i = $NF_STASH; t = "$($M['stash'])" })) }
    if ($M['commitAge'])   { $B['L1'].Add((I @{ k = 'age'; g = 'git'; p = 15; i = $NF_HISTORY; t = $M['commitAge'] })) }
  }
  if ($M['pr']) {
    $l = 0; $ci = ''
    switch ($M['pr']['status']) {
      'fail'    { $l = 2; $ci = " $NF_CROSS" }
      'pending' { $l = 1; $ci = " $NF_SPIN" }
      'pass'    { $ci = " $G$NF_CHECK" }
    }
    $B['L1'].Add((I @{ k = 'pr'; g = 'git'; p = 60; l = $l; i = $NF_PR; t = "#$($M['pr']['number'])$ci" }))
  }
  if ($M['runtime'])      { $B['L1'].Add((I @{ k = 'runtime'; g = 'where'; p = 30; i = $M['runtime']['icon']; t = $M['runtime']['name'] })) }
  if ($M['server'])       { $B['L1'].Add((I @{ k = 'server'; g = 'where'; p = 35; i = $NF_GLOBE; t = ":$($M['server'])" })) }
  if ($M['docker'] -gt 0) { $B['L1'].Add((I @{ k = 'docker'; g = 'where'; p = 25; i = $NF_DOCKER; t = "$($M['docker'])" })) }
  if ($M['battery']) {
    $l = if ($M['battery']['pct'] -le 20) { 2 } elseif ($M['battery']['pct'] -le 50) { 1 } else { 0 }
    $B['L1'].Add((I @{ k = 'battery'; g = 'where'; p = 20; l = $l; i = $NF_BATT; t = "$($M['battery']['pct'])%" }))
  }
  # Claude Code's own footer already shows the permission mode, so this stays
  # quiet: bypass is yellow rather than a permanent red that trains you to
  # ignore red.
  switch ($M['perm']) {
    'bypassPermissions' { $B['L1'].Add((I @{ k = 'perm'; g = 'alert'; p = 40; l = 1; i = $NF_WARN; t = 'yolo' })) }
    'acceptEdits'       { $B['L1'].Add((I @{ k = 'perm'; g = 'session'; p = 40; i = $NF_PEN; t = 'auto-edit' })) }
    'plan'              { $B['L1'].Add((I @{ k = 'perm'; g = 'session'; p = 40; i = $NF_PEN; t = 'plan' })) }
  }
  if ($M['envWarn']) { $B['L1'].Add((I @{ k = 'env'; g = 'alert'; p = 70; l = 2; i = $NF_WARN; t = '.env' })) }
  if ($M['update'])  { $B['L1'].Add((I @{ k = 'update'; g = 'alert'; p = 45; l = 1; i = $NF_UPDATE; t = "v$($M['update'])" })) }
  $mt = $M['model']; if ($M['effort']) { $mt += " $D$($M['effort'])" }
  $B['R1'].Add((I @{ k = 'model'; g = 'session'; p = 90; i = $NF_CHIP; t = $mt; s = $M['model'] }))
  $ct = $M['clock']; if ($M['dur']) { $ct += " $D$($M['dur'])" }
  $B['R1'].Add((I @{ k = 'clock'; g = 'session'; p = 40; i = $NF_CLOCK; t = $ct; s = $M['clock'] }))

  if ($null -ne $M['ctx']) {
    $l = LvUsed $M['ctx']
    $t = "$([math]::Round($M['ctx']))%"
    $full = $t; if ($l -ge 1 -and $null -ne $M['compactIn']) { $full += " ~$($M['compactIn']) turns" }
    $B['L2'].Add((I @{ k = 'ctx'; g = 'runway'; p = 100; l = $l; i = $NF_DB; lab = 'ctx'; t = $full; s = $t; m = @{ pct = $M['ctx'] } }))
  }
  if ($null -ne $M['fh']) {
    $elapsed = $null; $paced = $false
    if ($null -ne $M['fhRemS'] -and $M['fhRemS'] -gt 0 -and $M['fhRemS'] -le 18000) {
      $elapsed = (18000 - $M['fhRemS']) * 100 / 18000
      $paced = $M['fh'] -gt ($elapsed + 15)
    }
    $l = [math]::Max((LvUsed $M['fh']), $(if ($paced) { 1 } else { 0 }))
    $t = "$([math]::Round($M['fh']))%" + $(if ($paced) { [char]0x2191 })
    $when = if ($M['fh'] -ge 70 -and $null -ne $elapsed) { "$([math]::Floor($M['fhRemS'] / 60))m" } else { $M['fhReset'] }
    $full = $t; if ($when) { $full += " $D$when" }
    $B['L2'].Add((I @{ k = '5h'; g = 'runway'; p = 85; l = $l; i = $NF_TIMER; lab = '5h'; t = $full; s = $t; m = @{ pct = $M['fh']; tick = $elapsed } }))
  }
  if ($null -ne $M['sd']) {
    $B['L2'].Add((I @{ k = '7d'; g = 'runway'; p = 50; l = (LvUsed $M['sd']); i = $NF_CAL; lab = $M['sdLabel']; t = "$([math]::Round($M['sd']))%"; m = @{ pct = $M['sd'] } }))
  }
  if ($M['sonnet'] -ge 1) {
    $B['L2'].Add((I @{ k = 'sonnet'; g = 'runway'; p = 45; l = $M['sonnet']; i = $NF_SWAP; t = 'sonnet' + $(if ($M['sonnet'] -ge 2) { '!' } else { '?' }) }))
  }
  if ($M['spend']) {
    $sp = $M['spend']
    $t = "$([math]::Round($sp['pct']))%"
    $full = $t; if ($null -ne $sp['usd'] -and $null -ne $sp['limit']) { $full += " $D$(Money $sp['usd'])/$(Money $sp['limit'])" }
    $B['L2'].Add((I @{ k = 'spend'; g = 'runway'; p = 80; l = (LvUsed $sp['pct']); i = $NF_MONEY; lab = 'spend'; t = $full; s = $t; m = @{ pct = $sp['pct'] } }))
  }
  if ($M['cache']) {
    $c = $M['cache']
    $l = if (-not $c['warm'] -or $c['leftS'] -lt 60) { 1 } else { 0 }
    $t = if (-not $c['warm']) { 'cold' } elseif ($c['leftS'] -lt 60) { "$($c['leftS'])s" } else { "$([math]::Floor($c['leftS'] / 60))m" }
    $full = $t; if (-not $c['warm'] -and $c['recache']) { $full += " $D$(Human $c['recache'])" }
    $pct = if ($c['warm'] -and $c['ttlS'] -gt 0) { $c['leftS'] * 100 / $c['ttlS'] } else { 0 }
    $B['L2'].Add((I @{ k = 'cache'; g = 'runway'; p = 80; l = $l; i = $(if ($c['warm']) { $NF_FIRE } else { $NF_SNOW }); lab = 'cache'; t = $full; s = $t; m = @{ pct = $pct; kind = 'remain' } }))
  }
  if ($null -ne $M['cost']) {
    $t = Money $M['cost']; $full = $t
    if ($null -ne $M['rate']) { $full += " $D$(Money $M['rate'])/h" }
    $B['R2'].Add((I @{ k = 'cost'; g = 'cost'; p = 70; i = $NF_MONEY; t = $full; s = $t }))
  }
  if ($null -ne $M['linesAdd']) { $B['R2'].Add((I @{ k = 'lines'; g = 'cost'; p = 30; i = $NF_PEN; t = "+$($M['linesAdd']) -$($M['linesRem'])" })) }
  if ($null -ne $M['tok']) { $B['R2'].Add((I @{ k = 'tok'; g = 'cost'; p = 28; i = $NF_HASH; t = (Human $M['tok']) })) }

  if ($M['turns'] -gt 0) {
    $t = "$($M['turns']) turns"; $full = $t
    if ($null -ne $M['turnsPerH']) { $full += " $D$($M['turnsPerH'])/h" }
    $B['L3'].Add((I @{ k = 'turns'; g = 'session'; p = 40; i = $NF_COMMENT; t = $full; s = $t }))
  }
  if ($M['phase']) { $B['L3'].Add((I @{ k = 'phase'; g = 'session'; p = 25; i = $(if ($M['phase'] -eq 'build') { $NF_PEN } else { $NF_SEARCH }); t = $M['phase'] })) }
  if ($M['compactCount'] -gt 0) { $B['L3'].Add((I @{ k = 'compacts'; g = 'session'; p = 30; i = $NF_RECYCLE; t = "$($M['compactCount'])x compacted"; s = "$($M['compactCount'])x" })) }
  if ($null -ne $M['idleMin'])  { $B['L3'].Add((I @{ k = 'idle'; g = 'session'; p = 35; i = $NF_MOON; t = "idle $($M['idleMin'])m" })) }
  if ($null -ne $M['pile']) {
    $B['L3'].Add((I @{ k = 'pile'; g = 'git'; p = 50; l = $(if ($M['pile'] -ge 800) { 2 } else { 1 }); i = $NF_WARN; t = "$($M['pile']) uncommitted"; s = "$($M['pile'])" }))
  }
  if ($M['branchAge']) {
    $B['L3'].Add((I @{ k = 'branchAge'; g = 'git'; p = 30; i = $NF_GIT; t = "$($M['branchAge']['days'])d old $D$([char]0x2193)$($M['branchAge']['behind'])"; s = "$($M['branchAge']['days'])d" }))
  }
  if ($M['conflict']) { $B['L3'].Add((I @{ k = 'conflict'; g = 'git'; p = 60; l = 2; i = $NF_BOMB; t = 'merge conflicts'; s = 'conflicts' })) }
  if ($M['fw'])       { $B['L3'].Add((I @{ k = 'fw'; g = 'project'; p = 35; i = $NF_CUBE; t = $M['fw']; s = (ShortName $M['fw'] 12) })) }
  if ($null -ne $M['loc'])     { $B['L3'].Add((I @{ k = 'loc'; g = 'project'; p = 30; i = $NF_CODE; t = "$(Human $M['loc']) lines" })) }
  if ($null -ne $M['codePct']) { $B['L3'].Add((I @{ k = 'codePct'; g = 'project'; p = 15; i = $NF_PIE; t = "$($M['codePct'])% code" })) }
  if ($M['tokToday'] -gt 0) { $B['R3'].Add((I @{ k = 'today'; g = 'daily'; p = 25; i = $NF_SIGMA; t = "$(Human $M['tokToday']) today" })) }
  if ($M['streak'] -ge 2)   { $B['R3'].Add((I @{ k = 'streak'; g = 'daily'; p = 20; i = $NF_TROPHY; t = "$($M['streak'])d streak"; s = "$($M['streak'])d" })) }
  if ($null -ne $M['cpu'])  { $B['R3'].Add((I @{ k = 'cpu'; g = 'system'; p = 30; l = (LvUsed $M['cpu']); i = $NF_CPU; lab = 'cpu'; t = "$($M['cpu'])%"; m = @{ pct = $M['cpu'] } })) }
  if ($null -ne $M['ram'])  { $B['R3'].Add((I @{ k = 'ram'; g = 'system'; p = 30; l = (LvUsed $M['ram']); i = $NF_RAM; lab = 'ram'; t = "$($M['ram'])%"; m = @{ pct = $M['ram'] } })) }
  $B['R3'].Add((I @{ k = 'brand'; g = 'brand'; p = 5; t = "Claudefy v$($M['version']) ${D}by HoangAnhDev"; s = "v$($M['version'])" }))

  # display order, used when dropped items are put back on another line
  $o = 0
  foreach ($k in 'L1', 'R1', 'L2', 'R2', 'L3', 'R3') { foreach ($it in $B[$k]) { $it['o'] = $o++ } }
  $B
}

# --- fitting -----------------------------------------------------------------
# Claude Code cuts a line off with "…" past COLUMNS - 4, so every line is
# fitted to that: drop the least important items first (p >= 100 never goes),
# then shorten what is left. Each item carries .f (full) and .fs (short) drawn.
function WidthOf($items, [string]$sep) {
  if ($items.Count -eq 0) { return 0 }
  $sum = 0; foreach ($it in $items) { $sum += Vis $it['f'] }
  $sum + $sep.Length * ($items.Count - 1)
}
function Fits($L, $R, [int]$avail, [string]$sep, [int]$fixed) {
  $gap = if ($L.Count -gt 0 -and $R.Count -gt 0) { 2 } else { 0 }
  ((WidthOf $L $sep) + (WidthOf $R $sep) + $gap + $fixed) -le $avail
}
# No pipelines (Where-Object, Sort-Object...) anywhere in rendering, on purpose:
# each costs tens of ms on first use in a fresh process, and the status line is
# always a fresh process. Plain loops over a dozen items cost nothing.
#
# $floor: items at or above this priority are never dropped. Quiet lowers the
# bar on its first line, since what leaves it moves down rather than vanishing.
function Fit-Items($L, $R, [int]$avail, [string]$sep, [int]$fixed = 0, [int]$floor = 100) {
  $dropped = NewList
  while (-not (Fits $L $R $avail $sep $fixed)) {
    # least important first; on a tie, the one further along the line
    $min = $null
    foreach ($side in $L, $R) {
      foreach ($it in $side) {
        if ($it['p'] -ge $floor -or $it['k'] -eq 'dir') { continue }
        if ($null -eq $min -or $it['p'] -lt $min['p'] -or ($it['p'] -eq $min['p'] -and $it['o'] -gt $min['o'])) { $min = $it }
      }
    }
    if ($null -eq $min) { break }
    [void]$L.Remove($min); [void]$R.Remove($min); $dropped.Add($min)
  }
  # then switch to short forms, least important first
  while (-not (Fits $L $R $avail $sep $fixed)) {
    $min = $null
    foreach ($side in $L, $R) {
      foreach ($it in $side) {
        if ($it['f'] -ceq $it['fs']) { continue }
        if ($null -eq $min -or $it['p'] -lt $min['p']) { $min = $it }
      }
    }
    if ($null -eq $min) { break }
    $min['f'] = $min['fs']
  }
  , $dropped
}
function Set-Fmt($it, $fmt, $opt) { $it['f'] = & $fmt $it $it['t'] $opt; $it['fs'] = & $fmt $it $it['s'] $opt }
function Join-F($items, [string]$sep) {
  $parts = [System.Collections.Generic.List[string]]::new()
  foreach ($it in $items) { $parts.Add($it['f']) }
  [string]::Join($sep, $parts)
}
function Compose-LR($L, $R, [int]$avail, [string]$sep) {
  $null = Fit-Items $L $R $avail $sep
  $lt = Join-F $L $sep; $rt = Join-F $R $sep
  if (-not $rt) { return $lt }
  $lt + (' ' * [math]::Max(2, $avail - (Vis $lt) - (Vis $rt))) + $rt
}
function Has-Extras($B) {
  foreach ($side in $B['L3'], $B['R3']) { foreach ($it in $side) { if ($it['g'] -ne 'brand') { return $true } } }
  $false
}
function Pick($list, [string]$key) { foreach ($it in $list) { if ($it['k'] -eq $key) { return $it } }; $null }
function Without($list, [string[]]$keys) { $n = NewList; foreach ($it in $list) { if ($keys -notcontains $it['k']) { $n.Add($it) } }; , $n }

# --- A. Quiet: no backgrounds, colour only when something is off -------------
# Uses the 16 ANSI theme colours, so it follows whichever terminal theme is on.
$QLV = @("$e[39m", "$e[33m", "$e[31m")
$fmtQuiet = {
  param($it, [string]$t, $o)
  $lc = if ($it['g'] -eq 'brand') { "$e[90m" } else { $QLV[$it['l']] }
  $head = if ($it['lab']) { "$e[90m$($it['lab'])$e[0m " } elseif ($it['i']) { "$e[90m$($it['i'])$e[0m " } else { '' }
  "$head$lc$(Marks $t "$e[90m" $lc "$e[32m")$e[0m"
}
function Render-Quiet($B, [int]$cols) {
  $avail = $cols - 4; $sep = '  '
  # Line 1 is everything you check at a glance; whatever doesn't fit moves down
  # to line 2 ahead of the extras rather than disappearing.
  $l1 = NewList
  foreach ($it in $B['L1']) { $l1.Add($it) }
  $mi = Pick $B['R1'] 'model'; if ($mi) { $l1.Add($mi) }
  foreach ($it in $B['L2']) { $l1.Add($it) }
  foreach ($it in $B['R2']) { $l1.Add($it) }
  $ci = Pick $B['R1'] 'clock'; if ($ci) { $l1.Add($ci) }
  foreach ($it in $l1) { Set-Fmt $it $fmtQuiet $null }
  $spill = Fit-Items $l1 (NewList) $avail $sep 0 ([int]::MaxValue)
  $lines = @(Join-F $l1 $sep)
  # spilled items go first on line 2, back in their display order
  $l2 = NewList
  foreach ($it in $spill) {
    $at = 0; while ($at -lt $l2.Count -and $l2[$at]['o'] -lt $it['o']) { $at++ }
    $l2.Insert($at, $it)
  }
  foreach ($it in $B['L3']) { $l2.Add($it) }
  foreach ($it in $B['R3']) { $l2.Add($it) }
  $real = $false; foreach ($it in $l2) { if ($it['g'] -ne 'brand') { $real = $true; break } }
  if ($real) {
    foreach ($it in $l2) { Set-Fmt $it $fmtQuiet $null }
    $null = Fit-Items $l2 (NewList) $avail $sep
    $lines += Join-F $l2 $sep
  }
  , $lines
}

# --- B. Gauges: the runway is drawn as thin meters ---------------------------
# The 5h meter carries a tick at how much of the window has elapsed; a fill
# past the tick means quota is going faster than time.
function Meter([double]$pct, [int]$cells, [string]$fill, $tick) {
  $x    = [math]::Max(0, [math]::Min(100, $pct)) / 100 * $cells
  $full = [math]::Floor($x)
  $half = ($x - $full) -ge 0.5
  $tk   = if ($null -ne $tick) { [math]::Min($cells - 1, [math]::Floor($tick / 100 * $cells)) } else { -1 }
  $sb = ''
  for ($i = 0; $i -lt $cells; $i++) {
    if ($i -eq $tk)                  { $sb += "$(FgHex $PAL['text'])$([char]0x2503)" }
    elseif ($i -lt $full)            { $sb += "$(FgHex $fill)$([char]0x2501)" }
    elseif ($i -eq $full -and $half) { $sb += "$(FgHex $fill)$([char]0x2578)" }
    else                             { $sb += "$(FgHex $PAL['faint'])$([char]0x2501)" }
  }
  $sb
}
$fmtGauges = {
  param($it, [string]$t, $o)
  $D = FgHex $PAL['dim']
  $lc = if ($it['g'] -eq 'brand') { $D } else { FgHex @($PAL['text'], $PAL['yellow'], $PAL['red'])[$it['l']] }
  if ($it['m'] -and $o['cells'] -gt 0) {
    $fill = if ($it['m']['kind'] -eq 'remain') { if ($it['l']) { $PAL['yellow'] } else { $PAL['blue'] } } else { @($PAL['green'], $PAL['yellow'], $PAL['red'])[$it['l']] }
    $head = "$D$($it['lab']) $(Meter $it['m']['pct'] $o['cells'] $fill $it['m']['tick']) "
  } elseif ($it['lab']) { $head = "$D$($it['lab']) " }
  elseif ($it['i'])     { $head = "$D$($it['i']) " }
  else               { $head = '' }
  "$head$lc$(Marks $t $D $lc (FgHex $PAL['green']))$e[0m"
}
function Render-Gauges($B, [int]$cols) {
  $avail = $cols - 4; $sep = '   '
  $cells = if ($cols -ge 110) { 8 } elseif ($cols -ge 90) { 6 } elseif ($cols -ge 70) { 4 } else { 0 }
  foreach ($k in 'L1', 'R1') { foreach ($it in $B[$k]) { Set-Fmt $it $fmtGauges @{ cells = 0 } } }
  foreach ($k in 'L2', 'R2') { foreach ($it in $B[$k]) { Set-Fmt $it $fmtGauges @{ cells = $cells } } }
  foreach ($k in 'L3', 'R3') { foreach ($it in $B[$k]) { Set-Fmt $it $fmtGauges @{ cells = [math]::Min($cells, 5) } } }
  $lines = @((Compose-LR $B['L1'] $B['R1'] $avail $sep), (Compose-LR $B['L2'] $B['R2'] $avail $sep))
  if (Has-Extras $B) { $lines += (Compose-LR $B['L3'] (Without $B['R3'] 'brand') $avail $sep) }
  , $lines
}

# --- C. Editor bar: a vim/lualine status bar ---------------------------------
# One coloured block per line sums up its health; the rest sits on one band.
$fmtEditor = {
  param($it, [string]$t, $o)
  $D = FgHex $PAL['bandDim']
  $lc = if ($it['g'] -eq 'brand') { $D } else { FgHex @($PAL['text'], $PAL['yellow'], $PAL['red'])[$it['l']] }
  $head = if ($it['lab']) { "$D$($it['lab']) " } elseif ($it['i']) { "$D$($it['i']) " } else { '' }
  # no reset inside the band — a reset would punch a hole in the background
  "$head$lc$(Marks $t $D $lc (FgHex $PAL['green']))"
}
function Editor-Bar([int]$lvl, [string]$blockText, $L, $R, [string]$rightText, [int]$avail) {
  $BB = BgHex $PAL['band']
  $hex = @($PAL['blue'], $PAL['yellow'], $PAL['red'])[$lvl]
  $left  = "$(BgHex $hex)$(FgHex $PAL['bg']) $blockText $e[0m$(FgHex $hex)$BB$NF_ARROW"
  $right = "$BB$(FgHex $PAL['grey'])$NF_ARROWL$(BgHex $PAL['grey'])$(FgHex $PAL['text']) $rightText $e[0m"
  # +2 for the space either side of the band, +1 for the least padding inside it
  $fixed = (Vis $left) + (Vis $right) + 3
  $sep = '   '
  $null = Fit-Items $L $R $avail $sep $fixed
  $lt = Join-F $L $sep; $rt = Join-F $R $sep
  $pad = [math]::Max(1, $avail - ($fixed - 1) - (Vis $lt) - (Vis $rt))
  "$left$BB $lt$BB$(' ' * $pad)$rt$BB $right"
}
function Render-Editor($B, [int]$cols, $M) {
  $avail = $cols - 4
  foreach ($k in 'L1', 'R1', 'L2', 'R2', 'L3', 'R3') { foreach ($it in $B[$k]) { Set-Fmt $it $fmtEditor $null } }

  $L = Without $B['L1'] 'dir'
  $lv = 0; foreach ($it in $L) { if (($it['k'] -eq 'git' -or $it['g'] -eq 'alert') -and $it['l'] -gt $lv) { $lv = $it['l'] } }
  $lines = @(Editor-Bar $lv "$NF_FOLDER $(ShortName $M['dir'] 18)" $L (Without $B['R1'] 'clock') "$NF_CLOCK $($M['clock'])" $avail)

  $ctx = Pick $B['L2'] 'ctx'
  $L = Without $B['L2'] 'ctx'
  if ($ctx -and $ctx['l'] -ge 1 -and $null -ne $M['compactIn']) {
    $fc = I @{ k = 'compact'; g = 'runway'; p = 75; l = $ctx['l']; t = "~$($M['compactIn']) turns to compact"; s = "~$($M['compactIn']) turns" }
    Set-Fmt $fc $fmtEditor $null; $L.Insert(0, $fc)
  }
  $R = Without $B['R2'] 'cost'
  if ($null -ne $M['rate']) {
    $rt = I @{ k = 'rate'; g = 'cost'; p = 45; t = "$(Money $M['rate'])/h" }
    Set-Fmt $rt $fmtEditor $null; $R.Insert(0, $rt)
  }
  $blk = if ($ctx) { "ctx $([math]::Round($M['ctx']))%" } else { 'ctx' }
  $cost = if ($null -ne $M['cost']) { Money $M['cost'] } else { Money 0 }
  $lines += Editor-Bar $(if ($ctx) { $ctx['l'] } else { 0 }) $blk $L $R $cost $avail

  if (Has-Extras $B) {
    $L = Without $B['L3'] 'fw'; $R = Without $B['R3'] 'brand'
    $lv = 0; foreach ($it in @($L) + @($R)) { if ($it['l'] -gt $lv) { $lv = $it['l'] } }
    $blk = if ($M['fw']) { "$NF_CUBE $(ShortName $M['fw'] 14)" } else { "$NF_CUBE project" }
    $lines += Editor-Bar $lv $blk $L $R "v$($M['version'])" $avail
  }
  , $lines
}

# --- D. Capsules: rounded two-tone badges ------------------------------------
# The cap carries the hue of its group; the body stays neutral. A warning turns
# the whole capsule yellow or red, so those colours only ever mean "look here".
$CAP_HUE = @{
  where = $PAL['blue']; git = $PAL['green']; session = $PAL['purple']; runway = $PAL['cyan']; cost = $PAL['purple']
  alert = $PAL['red']; project = $PAL['blue']; daily = $PAL['grey']; system = $PAL['cyan']; brand = $PAL['grey']
}
$CAP_BODY = @('#3A3F4B', '#4A4434', '#4F3237')
$fmtCaps = {
  param($it, [string]$t, $o)
  $hue  = $CAP_HUE[$it['g']]; if (-not $hue) { $hue = $PAL['grey'] }
  $cap  = @($hue, $PAL['yellow'], $PAL['red'])[$it['l']]
  $body = $CAP_BODY[$it['l']]
  $capFg = if ($it['l'] -eq 0 -and $hue -eq $PAL['grey']) { $PAL['text'] } else { $PAL['bg'] }
  $icon = if ($it['i']) { $it['i'] } else { [char]0x2022 }
  $txt = if ($it['lab']) { "$($it['lab']) $t" } else { $t }
  # ($fgText, not $T — that is the same variable as the $t parameter)
  $fgText = FgHex $PAL['text']
  "$(FgHex $cap)$NF_CAPL$(BgHex $cap)$(FgHex $capFg)$icon $(BgHex $body)$fgText $(Marks $txt (FgHex $PAL['capsDim']) $fgText (FgHex $PAL['green'])) $e[0m$(FgHex $body)$NF_CAPR$e[0m"
}
function Render-Capsules($B, [int]$cols) {
  $avail = $cols - 4; $sep = ' '
  foreach ($k in 'L1', 'R1', 'L2', 'R2', 'L3', 'R3') { foreach ($it in $B[$k]) { Set-Fmt $it $fmtCaps $null } }
  $lines = @((Compose-LR $B['L1'] $B['R1'] $avail $sep), (Compose-LR $B['L2'] $B['R2'] $avail $sep))
  if (Has-Extras $B) { $lines += (Compose-LR $B['L3'] $B['R3'] $avail $sep) }
  , $lines
}

# --- dispatch ----------------------------------------------------------------
function Render-Lines([string]$style, $M, [int]$cols) {
  switch ($style) {
    'quiet'    { return , (Render-Quiet (Build-Items $M) $cols) }
    'gauges'   { return , (Render-Gauges (Build-Items $M) $cols) }
    'editor'   { return , (Render-Editor (Build-Items $M) $cols $M) }
    'capsules' { return , (Render-Capsules (Build-Items $M) $cols) }
  }
  , (Render-Classic $M)
}
function Get-ClaudefyStyle {
  $s = $env:CLAUDEFY_STYLE
  if (-not $s) {
    $cfg = Join-Path $env:USERPROFILE '.claude\claudefy.json'
    if (Test-Path $cfg) { try { $s = (Get-Content $cfg -Raw | ConvertFrom-Json).style } catch {} }
  }
  $s = "$s".Trim().ToLower()
  if ($STYLES -contains $s) { $s } else { 'classic' }
}
function Get-Cols([int]$explicit) {
  if ($explicit -gt 0) { return $explicit }
  $c = 0
  if ([int]::TryParse("$env:COLUMNS", [ref]$c) -and $c -gt 0) { return $c }
  try { $w = $Host.UI.RawUI.WindowSize.Width; if ($w -gt 0) { return $w } } catch {}
  120
}

# Sample sessions for -Preview: the same three moments the design mockups use.
function Get-SampleModel([string]$scenario) {
  $m = @{
    version = $CLAUDEFY_VER; dir = 'my-app'; model = 'Opus 5.5'; effort = 'xhigh'
    clock = (Get-Date).ToUniversalTime().AddHours(7).ToString('HH:mm')
    runtime = @{ icon = $NF_NODE; name = 'Node 22.11.0' }; commitAge = '25m'; sdLabel = '7d'
    tokToday = 21900000; streak = 8; fw = 'React'; loc = 5300; codePct = 76
  }
  $s = switch ($scenario) {
    'calm' { @{
      branch = 'main'; dirty = 0; ahead = 0; behind = 0; dur = '4m'
      ctxLeft = 82; ctx = 18; fh = 22; fhRemS = 9360; fhReset = '16:40'; sd = 41; sonnet = 0
      cache = @{ warm = $true; leftS = 245; ttlS = 300 }
      cost = 0.52; linesAdd = 3; linesRem = 1; tok = 52400; turns = 6; phase = 'explore'; cpu = 8; ram = 31
    } }
    'critical' { @{
      branch = 'main'; dirty = 14; ahead = 0; behind = 0; dur = '1h16m'; effort = 'max'
      perm = 'bypassPermissions'; envWarn = $true; server = '5173'
      ctxLeft = 12; ctx = 88; compactIn = 2; fh = 91; fhRemS = 1380; fhReset = '14:28'; sd = 77; sdLabel = '2d'; sonnet = 1
      cache = @{ warm = $false; leftS = 0; ttlS = 300; recache = 880000 }
      cost = 12.40; rate = 9.8; linesAdd = 1204; linesRem = 310; tok = 883100
      turns = 112; turnsPerH = 88; phase = 'build'; compactCount = 2; pile = 1514; cpu = 86; ram = 71
    } }
    default { @{
      branch = 'feat/checkout'; dirty = 3; ahead = 2; behind = 0; stash = 1; dur = '47m'
      pr = @{ number = 42; status = 'pending' }; server = '5173'; docker = 2; perm = 'acceptEdits'
      ctxLeft = 36; ctx = 64; compactIn = 9; fh = 58; fhRemS = 11700; fhReset = '17:20'; sd = 63; sdLabel = '3d'; sonnet = 1
      cache = @{ warm = $true; leftS = 52; ttlS = 300 }
      cost = 4.87; rate = 6.2; linesAdd = 412; linesRem = 87; tok = 642400
      turns = 48; turnsPerH = 61; phase = 'build'; compactCount = 1; branchAge = @{ days = 4; behind = 12 }; cpu = 23; ram = 48
    } }
  }
  foreach ($k in $s.Keys) { $m[$k] = $s[$k] }
  $m
}

if ($Preview) {
  $width = Get-Cols $Cols
  $list = if ($Preview -eq 'all') { $STYLES } else { @($Preview.ToLower()) }
  foreach ($st in $list) {
    if ($STYLES -notcontains $st) { continue }
    if ($list.Count -gt 1) { [Console]::Out.WriteLine("$e[90m$st$e[0m") }
    foreach ($ln in (Render-Lines $st (Get-SampleModel $Scenario) $width)) { [Console]::Out.WriteLine($ln) }
    if ($list.Count -gt 1) { [Console]::Out.WriteLine('') }
  }
  return
}

# The style picker. The installer and the Claudefy menu both call this, so the
# previews are always drawn by the very code that will render the real thing.
if ($Pick) {
  $cfgPath = Join-Path $env:USERPROFILE '.claude\claudefy.json'
  $INFO = [ordered]@{
    classic  = @('Classic',    'the 1.5 powerline look, every widget on 3-4 lines')
    quiet    = @('Quiet',      'no backgrounds; colour only when something needs you')
    gauges   = @('Gauges',     'context, quota and cache drawn as thin meters')
    editor   = @('Editor bar', 'a vim/lualine bar with a health block per line')
    capsules = @('Capsules',   'rounded two-tone badges, grouped by colour')
  }
  $names = @($INFO.Keys)
  $current = 'classic'
  if (Test-Path $cfgPath) { try { $c = "$((Get-Content $cfgPath -Raw | ConvertFrom-Json).style)".ToLower(); if ($names -contains $c) { $current = $c } } catch {} }
  # previews sit indented by 6, so fit them to what is left of the window
  $width = [math]::Max(60, [math]::Min(140, (Get-Cols $Cols) - 6))
  [Console]::Out.WriteLine('')
  [Console]::Out.WriteLine("  $e[90mEach style below shows the same sample session.$e[0m")
  $n = 0
  foreach ($st in $names) {
    $n++
    $mark = if ($st -eq $current) { "  $e[32m(current)$e[0m" } else { '' }
    [Console]::Out.WriteLine('')
    [Console]::Out.WriteLine("  $e[36m[$n]$e[0m $($INFO[$st][0])$mark  $e[90m$($INFO[$st][1])$e[0m")
    foreach ($ln in (Render-Lines $st (Get-SampleModel 'busy') $width)) { [Console]::Out.WriteLine("      $ln") }
  }
  $def = [array]::IndexOf($names, $current) + 1
  [Console]::Out.WriteLine('')
  $ans = Read-Host "  Style [1-$($names.Count), Enter keeps $def]"
  $idx = 0
  $chosen = if ([int]::TryParse("$ans".Trim(), [ref]$idx) -and $idx -ge 1 -and $idx -le $names.Count) { $names[$idx - 1] } else { $current }
  # keep any other keys already in the file
  $cfg = [ordered]@{}
  if (Test-Path $cfgPath) { try { (Get-Content $cfgPath -Raw | ConvertFrom-Json).PSObject.Properties | ForEach-Object { $cfg[$_.Name] = $_.Value } } catch {} }
  $cfg['style'] = $chosen
  New-Item -ItemType Directory -Force -Path (Split-Path $cfgPath) | Out-Null
  $cfg | ConvertTo-Json | Set-Content $cfgPath -Encoding UTF8
  [Console]::Out.WriteLine("  $e[32m$([char]0x2713)$e[0m Status line style: $($INFO[$chosen][0]). Claude Code shows it on its next refresh.")
  return
}

# ===========================================================================
# COLLECTION — read Claude Code's JSON and gather everything into $M
# ===========================================================================
$raw = [Console]::In.ReadToEnd()
if (-not $raw) { return }
try { $d = $raw | ConvertFrom-Json } catch { return }

# Optional debug: uncomment to capture full JSON for inspection
# $raw | Out-File -Encoding utf8 "$env:TEMP\claude-statusline-input.json"

# Model keys must not shadow Hashtable members: an absent $M.add reads as the
# Add() method, not $null (it once printed the method signature on line 2).
$M = @{ version = $CLAUDEFY_VER }

$cwd   = $d.workspace.current_dir; if (-not $cwd) { $cwd = $d.cwd }
$dir   = if ($cwd) { Split-Path -Leaf $cwd } else { '?' }
$model = if ($d.model.display_name) { $d.model.display_name } else { 'Claude' }
$M['dir'] = $dir; $M['model'] = $model
if ($d.effort.level)           { $M['effort']   = "$($d.effort.level)" }
if ($d.workspace.git_worktree) { $M['worktree'] = "$($d.workspace.git_worktree)" }

# === LINE 1: Workspace context ===========================================

# A render used to spawn six git processes: symbolic-ref, rev-parse, status,
# rev-list, stash list and log. `status --porcelain=v2 --branch` answers the
# first four at once, and the last two only change when HEAD or the stash log
# does, so they hang off a cache keyed on the HEAD commit. Steady state: one
# git process per render.
$branch = $null
$headOid = $null
if ($cwd -and (Test-Path $cwd)) {
  $dirty = 0; $ahead = 0; $behind = 0
  $st = & git -C $cwd status --porcelain=v2 --branch 2>$null
  if ($st) {
    $headName = $null
    foreach ($l in $st) {
      if     ($l.StartsWith('# branch.oid '))  { $headOid  = $l.Substring(13).Trim() }
      elseif ($l.StartsWith('# branch.head ')) { $headName = $l.Substring(14).Trim() }
      elseif ($l.StartsWith('# branch.ab ')) {
        $ab = ($l.Substring(12).Trim()) -split '\s+'
        if ($ab.Count -ge 2) {
          $ahead  = [int]($ab[0] -replace '^\+','')
          $behind = [int]($ab[1] -replace '^-','')
        }
      }
      elseif (-not $l.StartsWith('#')) { $dirty++ }
    }
    if ($headName -and $headName -ne '(detached)') { $branch = $headName }
    elseif ($headOid -and $headOid -ne '(initial)') { $branch = $headOid.Substring(0, [math]::Min(7, $headOid.Length)) }
  }
  if ($branch) {
    $M['branch'] = $branch; $M['dirty'] = $dirty; $M['ahead'] = $ahead; $M['behind'] = $behind

    # Stash count and commit time only move when HEAD or the stash log moves.
    # Key on both and the two spawns disappear on every unchanged render. The
    # commit is stored as a unix timestamp rather than git's relative wording,
    # so the label still ticks between refreshes — and no longer depends on
    # git's output being English.
    $gKey = "$headOid"
    $stashLog = Join-Path $cwd '.git\logs\refs\stash'
    try { if (Test-Path $stashLog) { $gKey += '-' + (Get-Item $stashLog).LastWriteTimeUtc.Ticks } } catch {}
    $gcCF = "$env:TEMP\claudefy-git-$(($cwd -replace '[\\/:*?""<>|]','_')).txt"
    $stashCount = 0; $commitUnix = 0L
    $gcHit = $false
    if (Test-Path $gcCF) {
      try {
        $gcP = (Get-Content $gcCF -Raw).Trim() -split '\s+'
        if ($gcP.Count -ge 3 -and $gcP[0] -eq $gKey) {
          $stashCount = [int]$gcP[1]; $commitUnix = [long]$gcP[2]; $gcHit = $true
        }
      } catch {}
    }
    if (-not $gcHit) {
      $stashCount = (& git -C $cwd stash list 2>$null | Measure-Object).Count
      $ct = & git -C $cwd log -1 --format=%ct 2>$null
      if ($ct) { try { $commitUnix = [long]$ct } catch {} }
      Set-Content $gcCF -Value "$gKey $stashCount $commitUnix" -Encoding UTF8
    }

    $M['stash'] = $stashCount

    if ($commitUnix -gt 0) {
      # Same thresholds git uses for %cr (90s / 90min / 36h / 14d / 8w / 12mo),
      # so the label reads exactly as it did when git formatted it.
      $age = [DateTimeOffset]::UtcNow.ToUnixTimeSeconds() - $commitUnix
      if ($age -lt 0) { $age = 0 }
      $short = if     ($age -lt 90)       { "$([math]::Round($age))s" }
               elseif ($age -lt 5400)     { "$([math]::Round($age / 60))m" }
               elseif ($age -lt 129600)   { "$([math]::Round($age / 3600))h" }
               elseif ($age -lt 1209600)  { "$([math]::Round($age / 86400))d" }
               elseif ($age -lt 4838400)  { "$([math]::Round($age / 604800))w" }
               elseif ($age -lt 31556952) { "$([math]::Round($age / 2629746))mo" }
               else                       { "$([math]::Round($age / 31556952))y" }
      $M['commitAge'] = $short
    }
  }
}

# Runtime detection (cached 60s per cwd, as on Linux/macOS).
# Every branch below shells out to a version flag — `node --version` and
# friends — so without the cache each render spawned another whole process
# just to be told the same version number again.
$runtime = $null
$rtCF = "$env:TEMP\claudefy-runtime-$(($cwd -replace '[\\/:*?""<>|]','_')).txt"
$rtFresh = $false
if (Test-Path $rtCF) {
  $rtAge = (Get-Date).ToUniversalTime() - (Get-Item $rtCF).LastWriteTimeUtc
  if ($rtAge.TotalSeconds -lt 60 -and $rtAge.TotalSeconds -ge 0) { $rtFresh = $true }
}
if ($rtFresh) {
  try {
    $rtRaw = (Get-Content $rtCF -Raw).Trim()
    if ($rtRaw) {
      $rtP = $rtRaw -split '\|', 2
      if ($rtP.Count -eq 2) { $runtime = @{ icon = $rtP[0]; name = $rtP[1] } }
    }
  } catch {}
}
elseif ($cwd -and (Test-Path $cwd)) {
  if (Test-Path (Join-Path $cwd 'package.json')) {
    $v = & node --version 2>$null
    if ($v) { $runtime = @{ icon = $NF_NODE; name = ("Node " + ($v -replace '^v','')) } }
  }
  elseif ((Test-Path (Join-Path $cwd 'pyproject.toml')) -or (Test-Path (Join-Path $cwd 'requirements.txt')) -or (Test-Path (Join-Path $cwd 'setup.py')) -or (Test-Path (Join-Path $cwd 'Pipfile'))) {
    $v = & python --version 2>$null
    if (-not $v) { $v = & python3 --version 2>$null }
    if ($v -and $v -match 'Python (\d+\.\d+(\.\d+)?)') {
      $runtime = @{ icon = $NF_PYTHON; name = "Py $($Matches[1])" }
    }
  }
  elseif (Test-Path (Join-Path $cwd 'Cargo.toml')) {
    $v = & rustc --version 2>$null
    if ($v -and $v -match 'rustc (\d+\.\d+\.\d+)') {
      $runtime = @{ icon = $NF_RUST; name = "Rust $($Matches[1])" }
    }
  }
  elseif (Test-Path (Join-Path $cwd 'go.mod')) {
    $v = & go version 2>$null
    if ($v -and $v -match 'go(\d+\.\d+(\.\d+)?)') {
      $runtime = @{ icon = $NF_GO; name = "Go $($Matches[1])" }
    }
  }
  elseif (Test-Path (Join-Path $cwd 'pubspec.yaml')) {
    $v = & flutter --version 2>$null
    if ($v -and $v -match 'Flutter (\d+\.\d+\.\d+)') {
      $runtime = @{ icon = $NF_FLUTTER; name = "Flutter $($Matches[1])" }
    }
  }
  elseif ((Get-ChildItem $cwd -Filter '*.csproj' -ErrorAction SilentlyContinue | Select-Object -First 1) -or
          (Get-ChildItem $cwd -Filter '*.sln'    -ErrorAction SilentlyContinue | Select-Object -First 1)) {
    $v = & dotnet --version 2>$null
    if ($v) { $runtime = @{ icon = $NF_DOTNET; name = ".NET $v" } }
  }
  elseif ((Test-Path (Join-Path $cwd 'pom.xml')) -or (Test-Path (Join-Path $cwd 'build.gradle')) -or (Test-Path (Join-Path $cwd 'build.gradle.kts'))) {
    $v = & java --version 2>$null | Select-Object -First 1
    if ($v -and $v -match '(\d+\.\d+\.\d+)') {
      $runtime = @{ icon = $NF_JAVA; name = "Java $($Matches[1])" }
    }
  }
  elseif (Test-Path (Join-Path $cwd 'Gemfile')) {
    $v = & ruby --version 2>$null
    if ($v -and $v -match 'ruby (\d+\.\d+\.\d+)') {
      $runtime = @{ icon = $NF_RUBY; name = "Ruby $($Matches[1])" }
    }
  }
}
# Written even when nothing was detected, so a project with no recognised
# runtime doesn't re-probe on every render.
if (-not $rtFresh) {
  $rtLine = if ($runtime) { "$($runtime.icon)|$($runtime.name)" } else { '' }
  try { Set-Content $rtCF -Value $rtLine -Encoding UTF8 } catch {}
}
if ($runtime) { $M['runtime'] = $runtime }

# PR + CI status (cached 60s)
if ($branch -and (Get-Command gh -ErrorAction SilentlyContinue)) {
  $cacheKey = ($cwd + '|' + $branch) -replace '[\\/:*?"<>|]','_'
  $cacheFile = "$env:TEMP\claude-pr-cache-$cacheKey.json"
  # Freshness is tracked separately from the payload on purpose. Testing the
  # payload alone cannot tell "cache expired" from "cache says there is no open
  # PR" — so on any branch without a PR, the common case, this re-ran `gh pr
  # list` on every single render, network round trip and all.
  $pr = $null
  $prFresh = $false
  if (Test-Path $cacheFile) {
    try {
      $cache = Get-Content $cacheFile -Raw | ConvertFrom-Json
      $age = (Get-Date).ToUniversalTime() - ([datetime]$cache.timestamp).ToUniversalTime()
      if ($age.TotalSeconds -lt 60 -and $age.TotalSeconds -ge 0) { $pr = $cache.pr; $prFresh = $true }
    } catch {}
  }
  if (-not $prFresh) {
    try {
      $prJsonRaw = & gh pr list --head $branch --state open --json number,statusCheckRollup,reviewDecision -L 1 2>$null
      if ($prJsonRaw) {
        $arr = $prJsonRaw | ConvertFrom-Json
        if ($arr -and $arr.Count -gt 0) { $pr = $arr[0] }
      }
      @{ timestamp = (Get-Date).ToUniversalTime().ToString('o'); pr = $pr } | ConvertTo-Json -Depth 10 | Set-Content $cacheFile -Encoding UTF8
    } catch {}
  }
  if ($pr) {
    $prStatus = 'none'
    if ($pr.statusCheckRollup -and $pr.statusCheckRollup.Count -gt 0) {
      $concl = $pr.statusCheckRollup | ForEach-Object { $_.conclusion } | Where-Object { $_ }
      if ($concl -contains 'FAILURE' -or $concl -contains 'CANCELLED' -or $concl -contains 'TIMED_OUT') {
        $prStatus = 'fail'
      } elseif (($concl | Where-Object { $_ -ne 'SUCCESS' -and $_ -ne 'NEUTRAL' -and $_ -ne 'SKIPPED' }).Count -gt 0) {
        $prStatus = 'pending'
      } else {
        $prStatus = 'pass'
      }
    }
    $M['pr'] = @{ number = $pr.number; status = $prStatus }
  }
}

# Widget: battery (laptops — shown when discharging or low; cached 60s)
$btCF = "$env:TEMP\claudefy-batt.txt"
$btRefresh = $true
if (Test-Path $btCF) {
  $btAge = (Get-Date).ToUniversalTime() - (Get-Item $btCF).LastWriteTimeUtc
  if ($btAge.TotalSeconds -lt 60) { $btRefresh = $false }
}
if ($btRefresh) {
  $bLine = ''
  try {
    $batt = Get-CimInstance Win32_Battery -ErrorAction Stop | Select-Object -First 1
    if ($batt) { $bLine = "$([int]$batt.EstimatedChargeRemaining) $($batt.BatteryStatus)" }
  } catch {}
  Set-Content $btCF -Value $bLine -Encoding UTF8
}
$bRaw = ''
try { $bRaw = ((Get-Content $btCF -Raw).Trim()) } catch {}
if ($bRaw) {
  $bParts = $bRaw -split '\s+'
  $bPct = [int]$bParts[0]
  $bStat = if ($bParts.Count -gt 1) { $bParts[1] } else { '' }
  if ($bStat -eq '1' -or $bPct -le 30) { $M['battery'] = @{ pct = $bPct } }
}

# Widget: running Docker containers (cached 60s)
if (Get-Command docker -ErrorAction SilentlyContinue) {
  $dkCF = "$env:TEMP\claudefy-docker.txt"
  $dkRefresh = $true
  if (Test-Path $dkCF) {
    $dkAge = (Get-Date).ToUniversalTime() - (Get-Item $dkCF).LastWriteTimeUtc
    if ($dkAge.TotalSeconds -lt 60) { $dkRefresh = $false }
  }
  if ($dkRefresh) {
    $dkNew = (& docker ps -q 2>$null | Measure-Object).Count
    Set-Content $dkCF -Value $dkNew -Encoding UTF8
  }
  $dkN = 0
  try { $dkN = [int](Get-Content $dkCF -Raw).Trim() } catch {}
  $M['docker'] = $dkN
}

# Widget: dev server alive on a common port (TCP probe, cached 30s).
# With every port closed this waits out 120ms x 5 ports, so probing on every
# render spent up to 600ms discovering nothing. A dev server doesn't come and
# go between two renders; 30s is soon enough to notice one.
$spCF = "$env:TEMP\claudefy-devport.txt"
$spRefresh = $true
if (Test-Path $spCF) {
  $spAge = (Get-Date).ToUniversalTime() - (Get-Item $spCF).LastWriteTimeUtc
  if ($spAge.TotalSeconds -lt 30) { $spRefresh = $false }
}
if ($spRefresh) {
  $srvPort = ''
  foreach ($p in 3000, 5173, 8080, 4200, 8000) {
    $tc = New-Object System.Net.Sockets.TcpClient
    try {
      $iar = $tc.BeginConnect('127.0.0.1', $p, $null, $null)
      if ($iar.AsyncWaitHandle.WaitOne(120) -and $tc.Connected) { $srvPort = "$p" }
    } catch {}
    $tc.Close()
    if ($srvPort) { break }
  }
  Set-Content $spCF -Value $srvPort -Encoding UTF8
}
$srvPort = ''
try { $srvPort = ((Get-Content $spCF -Raw).Trim()) } catch {}
if ($srvPort) { $M['server'] = $srvPort }

# Widget: permission mode — safety cue.
# Claude Code stopped sending permission_mode to the status line (absent as of
# 2.1.333). The transcript still records it on every prompt you send, so read
# the most recent one from its tail. It can lag a Shift+Tab until your next
# prompt; the last value seen is kept per session for when the tail holds none.
$perm = $d.permission_mode
if (-not $perm) { $perm = $d.permissionMode }
if (-not $perm -and $d.transcript_path -and (Test-Path $d.transcript_path)) {
  # Cache line: "<size>-<mtime ticks> <mode>"; an unchanged transcript costs one stat.
  $pmCF = "$env:TEMP\claudefy-perm-$($d.session_id).txt"
  try {
    $pmItem = Get-Item $d.transcript_path
    $pmKey = "$($pmItem.Length)-$($pmItem.LastWriteTimeUtc.Ticks)"
    $pmOld = if (Test-Path $pmCF) { (Get-Content $pmCF -Raw).Trim() -split ' ', 2 } else { @() }
    if ($pmOld.Count -eq 2 -and $pmOld[0] -eq $pmKey) { $perm = $pmOld[1] }
    else {
      $fs = [System.IO.File]::Open($d.transcript_path, [System.IO.FileMode]::Open, [System.IO.FileAccess]::Read, [System.IO.FileShare]::ReadWrite)
      try {
        $n = [int][math]::Min(262144, $fs.Length)
        $null = $fs.Seek(-$n, [System.IO.SeekOrigin]::End)
        $buf = New-Object byte[] $n
        $got = $fs.Read($buf, 0, $n)
        $pmAll = [regex]::Matches([System.Text.Encoding]::UTF8.GetString($buf, 0, $got), '"permissionMode":"(\w+)"')
        if ($pmAll.Count -gt 0) { $perm = $pmAll[$pmAll.Count - 1].Groups[1].Value }
      } finally { $fs.Dispose() }
      # none in the tail: keep the last mode this session was seen in
      if (-not $perm -and $pmOld.Count -eq 2) { $perm = $pmOld[1] }
      Set-Content $pmCF -Value "$pmKey $perm" -Encoding UTF8
    }
  } catch {}
}
$M['perm'] = $perm

$M['clock'] = (Get-Date).ToUniversalTime().AddHours(7).ToString('HH:mm')
$durMs = $d.cost.total_duration_ms
if ($null -ne $durMs) {
  $totalMin = [math]::Floor([double]$durMs / 60000)
  # (not $m: PowerShell names are case-insensitive, and $M is the model)
  $durH = [math]::Floor($totalMin / 60)
  $durMin = $totalMin % 60
  $M['dur'] = if ($durH -gt 0) { "${durH}h${durMin}m" } else { "${durMin}m" }
}

# Claudefy update check (cached 24h)
$updateAvail = $null
try {
  $ucFile = "$env:TEMP\claudefy-update-check.json"
  $latestVer = $null; $needCheck = $true
  if (Test-Path $ucFile) {
    $uc = Get-Content $ucFile -Raw | ConvertFrom-Json
    $ucAge = (Get-Date).ToUniversalTime() - ([datetime]$uc.timestamp).ToUniversalTime()
    if ($ucAge.TotalSeconds -lt 86400) { $needCheck = $false; $latestVer = $uc.latest_version }
  }
  if ($needCheck) {
    $rel = Invoke-RestMethod 'https://api.github.com/repos/hasoftware/Claudefy/releases/latest' -Headers @{'User-Agent'='Claudefy'} -TimeoutSec 3 -ErrorAction Stop
    $latestVer = $rel.tag_name -replace '^v',''
    @{ timestamp = (Get-Date).ToUniversalTime().ToString('o'); latest_version = $latestVer } | ConvertTo-Json | Set-Content $ucFile -Encoding UTF8
  }
  if ($latestVer -and ([version]$latestVer -gt [version]$CLAUDEFY_VER)) { $updateAvail = $latestVer }
} catch {}
if ($updateAvail) { $M['update'] = $updateAvail }

# .env safety check (cached 5min)
$envWarning = $false
if ($cwd -and (Test-Path $cwd)) {
  $envCK = ($cwd) -replace '[\\/:*?"<>|]','_'
  $envCF = "$env:TEMP\claudefy-env-$envCK.txt"
  $needEC = $true
  if (Test-Path $envCF) {
    $ecAge = (Get-Date).ToUniversalTime() - (Get-Item $envCF).LastWriteTimeUtc
    if ($ecAge.TotalSeconds -lt 300) { $needEC = $false; $envWarning = (Get-Content $envCF -Raw).Trim() -eq '1' }
  }
  if ($needEC) {
    $envFs = Get-ChildItem $cwd -Filter '.env*' -File -ErrorAction SilentlyContinue
    foreach ($ef in $envFs) {
      $ign = & git -C $cwd check-ignore $ef.Name 2>$null
      if (-not $ign) { $envWarning = $true; break }
    }
    Set-Content $envCF -Value $(if ($envWarning) {'1'} else {'0'}) -Encoding UTF8
  }
}
if ($envWarning) { $M['envWarn'] = $true }

# === LINE 2: Resource usage ==============================================
$ctx = $d.context_window.remaining_percentage
if ($null -ne $ctx) {
  $M['ctxLeft'] = [double]$ctx
  $M['ctx'] = if ($null -ne $d.context_window.used_percentage) { [double]$d.context_window.used_percentage } else { 100 - [double]$ctx }
}

$fh = $d.rate_limits.five_hour.used_percentage
if ($null -ne $fh) {
  $M['fh'] = [double]$fh
  $fhReset = $d.rate_limits.five_hour.resets_at
  if ($null -ne $fhReset) {
    try { $M['fhRemS'] = [long]$fhReset - [DateTimeOffset]::UtcNow.ToUnixTimeSeconds() } catch {}
  }
  $resetTime = ToHanoi $d.rate_limits.five_hour.resets_at
  if ($resetTime) { $M['fhReset'] = $resetTime }
}

$sd = $d.rate_limits.seven_day.used_percentage
$sdLabel = "7d"
$sdReset = $d.rate_limits.seven_day.resets_at
if ($null -ne $sdReset) {
  try {
    $nowUnix = [DateTimeOffset]::UtcNow.ToUnixTimeSeconds()
    $remDays = [math]::Ceiling(([long]$sdReset - $nowUnix) / 86400.0)
    if ($remDays -ge 1 -and $remDays -le 7) { $sdLabel = "${remDays}d" }
  } catch {}
}
$M['sdLabel'] = $sdLabel
if ($null -ne $sd) { $M['sd'] = [double]$sd }

# Smart Model Hint — suggest switching to Sonnet when Opus quota is high.
# (There is no separate rate_limits.seven_day_opus — the old widget that read
# it never rendered — so the weekly window stands in for it on an Opus model.)
$M['sonnet'] = 0
if ($null -ne $sd -and $d.model.id -and "$($d.model.id)" -match 'opus') {
  if ([double]$sd -ge 80) { $M['sonnet'] = 2 } elseif ([double]$sd -ge 60) { $M['sonnet'] = 1 }
}

# Behind a Claude apps gateway with a spend limit (Claude Code 2.1.251+).
$spl = $d.rate_limits.spend_limit
if ($spl -and $null -ne $spl.used_percentage) {
  $M['spend'] = @{ pct = [double]$spl.used_percentage; usd = $spl.used_usd; limit = $spl.limit_usd; period = $spl.period }
}

# Prompt cache (Claude Code 2.1.251+): how long until the cached prefix goes
# cold, and what the next request re-caches if it does. Claude Code re-renders
# the status line itself when expires_at passes, so this needs no timer.
$pc = $d.prompt_cache
if ($pc -and $pc.caching_observed) {
  $ttlS = if ("$($pc.ttl)" -eq '1h') { 3600 } else { 300 }
  $leftS = 0
  if ($pc.warm -and $null -ne $pc.expires_at) {
    try { $leftS = [math]::Max(0, [long]$pc.expires_at - [DateTimeOffset]::UtcNow.ToUnixTimeSeconds()) } catch {}
  }
  $M['cache'] = @{ warm = [bool]($pc.warm -and $leftS -gt 0); leftS = $leftS; ttlS = $ttlS; recache = $pc.recache_tokens_if_cold }
}

$cost = $d.cost.total_cost_usd
if ($null -ne $cost) {
  $M['cost'] = [double]$cost
  # Widget: burn rate $/h (needs >5 min of session for a stable number)
  if ($null -ne $durMs -and [double]$durMs -gt 300000 -and [double]$cost -gt 0) {
    $M['rate'] = [double]$cost * 3600000 / [double]$durMs
  }
}

$added   = $d.cost.total_lines_added
$removed = $d.cost.total_lines_removed
if (($null -ne $added) -or ($null -ne $removed)) {
  $M['linesAdd'] = if ($null -ne $added)   { [int]$added }   else { 0 }
  $M['linesRem'] = if ($null -ne $removed) { [int]$removed } else { 0 }
}

$tok = $null
$inTok  = $d.context_window.total_input_tokens
$outTok = $d.context_window.total_output_tokens
if ($null -ne $inTok -or $null -ne $outTok) {
  $a = if ($null -ne $inTok)  { [double]$inTok }  else { 0 }
  $b = if ($null -ne $outTok) { [double]$outTok } else { 0 }
  $tok = $a + $b
}
if ($null -ne $tok) { $M['tok'] = $tok }

# Turns (from transcript) + session widgets that need the transcript.
# The three scans these need (turns, phase, compact count) read the whole file
# and were the bulk of a render: ~264ms of ~425ms measured. None of them can
# change unless the transcript does, so they share one cache keyed on its size
# and mtime. While the session sits idle — which is exactly when
# refreshInterval fires — this collapses to a single stat().
$tp = $d.transcript_path
if ($tp -and (Test-Path $tp)) {
  $tpItem = Get-Item $tp
  $tpLen  = $tpItem.Length
  $tpKey  = "$tpLen-$($tpItem.LastWriteTimeUtc.Ticks)"
  $txCF   = "$env:TEMP\claudefy-tx-$($d.session_id).txt"
  $turns = 0; $buildN = 0; $exploreN = 0; $cpt = 0
  $txHit = $false
  # Cache line: key checkpointByte turns buildN exploreN cpt
  $scanFrom = 0L; $baseTurns = 0; $baseCpt = 0
  if (Test-Path $txCF) {
    try {
      $txP = (Get-Content $txCF -Raw).Trim() -split '\s+'
      if ($txP.Count -ge 6) {
        if ($txP[0] -eq $tpKey) {
          $turns = [int]$txP[2]; $buildN = [int]$txP[3]; $exploreN = [int]$txP[4]; $cpt = [int]$txP[5]
          $txHit = $true
        } else {
          # Transcripts are append-only, so a previous checkpoint lets us count
          # only the bytes added since. Without this the two full-file scans
          # grow with the session: ~108ms at 2.9MB, seconds at 20MB, paid again
          # on every message.
          $cp = [long]$txP[1]
          if ($cp -gt 0 -and $cp -le $tpLen) { $scanFrom = $cp; $baseTurns = [int]$txP[2]; $baseCpt = [int]$txP[5] }
        }
      }
    } catch {}
  }
  if (-not $txHit) {
    $countSub = {
      param([string]$hay, [string]$needle)
      $n = 0; $i = 0
      while (($i = $hay.IndexOf($needle, $i)) -ge 0) { $n++; $i += $needle.Length }
      $n
    }
    $checkpoint = $scanFrom
    $turns = $baseTurns; $cpt = $baseCpt
    # Read the tail by byte offset, the way `tail -c` does on the other two
    # platforms. `Get-Content -Tail 300` counts lines by walking the file
    # backwards, and a transcript is JSONL whose lines are whole messages —
    # often tens of KB each. That degrades catastrophically as a session grows:
    # measured 231ms at 1.35MB and 19,698ms at 2.87MB, against 22ms here.
    # FileShare ReadWrite so we never block Claude Code appending to it.
    try {
      $fs = [System.IO.File]::Open($tp, [System.IO.FileMode]::Open, [System.IO.FileAccess]::Read, [System.IO.FileShare]::ReadWrite)
      try {
        # Locate the final newline, so a record still mid-write is never counted
        # early — nor counted twice once it lands.
        $tailPartial = ''
        $probeLen = [int][math]::Min(65536, $fs.Length)
        if ($probeLen -gt 0) {
          $null = $fs.Seek(-$probeLen, [System.IO.SeekOrigin]::End)
          $pbuf = New-Object byte[] $probeLen
          $pread = $fs.Read($pbuf, 0, $probeLen)
          $ptxt = [System.Text.Encoding]::UTF8.GetString($pbuf, 0, $pread)
          $pnl = $ptxt.LastIndexOf("`n")
          if ($pnl -ge 0) { $tailPartial = $ptxt.Substring($pnl + 1) } else { $tailPartial = $ptxt }
        }
        $completeLen = $tpLen - [System.Text.Encoding]::UTF8.GetByteCount($tailPartial)

        if ($scanFrom -gt 0 -and $scanFrom -le $completeLen) {
          # Warm: count only the complete bytes appended since the checkpoint.
          $addLen = [int]($completeLen - $scanFrom)
          if ($addLen -gt 0) {
            $null = $fs.Seek($scanFrom, [System.IO.SeekOrigin]::Begin)
            $abuf = New-Object byte[] $addLen
            $aread = $fs.Read($abuf, 0, $addLen)
            $chunk = [System.Text.Encoding]::UTF8.GetString($abuf, 0, $aread)
            $turns += & $countSub $chunk '"type":"user"'
            $cpt   += & $countSub $chunk 'compact_boundary'
          }
        } else {
          # Cold — no usable checkpoint, so the whole file has to be counted.
          # Select-String streams it (~18ms/MB); materialising 29MB as one
          # string instead cost 31s, which is what a `--resume` used to pay.
          $turns = (Select-String -Path $tp -Pattern '"type":"user"' -SimpleMatch | Measure-Object).Count
          $cpt   = (Select-String -Path $tp -Pattern 'compact_boundary' -SimpleMatch | Measure-Object).Count
          if ($tailPartial) {
            $turns -= & $countSub $tailPartial '"type":"user"'
            $cpt   -= & $countSub $tailPartial 'compact_boundary'
          }
        }
        $checkpoint = $completeLen
        # Phase is a rolling window, not a running total — always the tail.
        $tailLen = [int][math]::Min(150000, $fs.Length)
        $null = $fs.Seek(-$tailLen, [System.IO.SeekOrigin]::End)
        $buf = New-Object byte[] $tailLen
        $read = $fs.Read($buf, 0, $tailLen)
        $recent = [System.Text.Encoding]::UTF8.GetString($buf, 0, $read)
      } finally { $fs.Dispose() }
      $buildN   = ([regex]::Matches($recent, '"name":"(Edit|Write|NotebookEdit)"')).Count
      $exploreN = ([regex]::Matches($recent, '"name":"(Read|Grep|Glob)"')).Count
    } catch {}
    Set-Content $txCF -Value "$tpKey $checkpoint $turns $buildN $exploreN $cpt" -Encoding UTF8
  }

  if ($turns -gt 0) {
    $M['turns'] = $turns
    # Widget: session velocity (turns/hour, needs >10 min)
    if ($null -ne $durMs -and [double]$durMs -gt 600000) {
      $M['turnsPerH'] = [math]::Floor($turns * 3600000 / [double]$durMs)
    }

    # Widget: auto-compact forecast — per-session context burn rate.
    # First render stores (turns, ctx); later renders extrapolate to ~10% left.
    $sessionId = $d.session_id
    if ($null -ne $ctx -and $sessionId) {
      $fcCF = "$env:TEMP\claudefy-ctx-$sessionId.txt"
      $ctxInt = [math]::Floor([double]$ctx)
      if (-not (Test-Path $fcCF)) {
        Set-Content $fcCF -Value "$turns $ctxInt" -Encoding UTF8
      } else {
        try {
          $fcParts = (Get-Content $fcCF -Raw).Trim() -split '\s+'
          $fcDt = $turns - [int]$fcParts[0]
          $fcDc = [int]$fcParts[1] - $ctxInt
          if ($fcDt -ge 3 -and $fcDc -gt 0 -and $ctxInt -le 60) {
            $fcLeft = [math]::Floor(($ctxInt - 10) * $fcDt / $fcDc)
            if ($fcLeft -ge 0 -and $fcLeft -le 30) { $M['compactIn'] = $fcLeft }
          }
        } catch {}
      }
    }
  }

  # Widget: session phase — exploring vs building, from recent tool calls
  if (($buildN + $exploreN) -ge 5) {
    $M['phase'] = if ($buildN -ge $exploreN) { 'build' } else { 'explore' }
  }

  # Widget: compact count — how many times this session lost its memory
  $M['compactCount'] = $cpt

  # Widget: idle time since the transcript was last written
  try {
    $idleS = ((Get-Date).ToUniversalTime() - (Get-Item $tp).LastWriteTimeUtc).TotalSeconds
    if ($idleS -ge 600) { $M['idleMin'] = [math]::Floor($idleS / 60) }
  } catch {}
}

# === LINE 3: Project DNA (DevRadar — cached by git HEAD, TTL 10min) ======

# --- Git health widgets: uncommitted pile, branch age, conflict radar ------
if ($branch) {
  # Widget: big uncommitted pile — AI writes fast, commit before you drown
  if ($dirty -gt 0) {
    $ucl = 0
    $nums = @(& git -C $cwd diff --numstat 2>$null) + @(& git -C $cwd diff --cached --numstat 2>$null)
    foreach ($ln in $nums) {
      $pp = "$ln" -split '\s+'
      if ($pp.Count -ge 2) {
        $x = 0; $y = 0
        [void][int]::TryParse($pp[0], [ref]$x)
        [void][int]::TryParse($pp[1], [ref]$y)
        $ucl += $x + $y
      }
    }
    if ($ucl -ge 300) { $M['pile'] = $ucl }
  }

  # Branch age vs main + conflict radar (cached 5 min per cwd|branch).
  # Which of main/master exists is cached with it: probing that cost one or two
  # `git show-ref` spawns on every render of a feature branch.
  # Cache line: "<age days> <behind> <conflict 0|1> <main|master|->"
  if ($branch -ne 'main' -and $branch -ne 'master') {
    $ghCK = ($cwd + '|' + $branch) -replace '[\\/:*?"<>|]','_'
    $ghCF = "$env:TEMP\claudefy-githealth-$ghCK.txt"
    $ghp = @()
    if (Test-Path $ghCF) {
      $ghAge = (Get-Date).ToUniversalTime() - (Get-Item $ghCF).LastWriteTimeUtc
      if ($ghAge.TotalSeconds -lt 300) { try { $ghp = (Get-Content $ghCF -Raw).Trim() -split '\s+' } catch {} }
    }
    if ($ghp.Count -lt 4) {   # stale, missing, or a 1.5.x line without the ref
      $mainRef = $null
      & git -C $cwd show-ref --verify --quiet refs/heads/main 2>$null
      if ($LASTEXITCODE -eq 0) { $mainRef = 'main' }
      else {
        & git -C $cwd show-ref --verify --quiet refs/heads/master 2>$null
        if ($LASTEXITCODE -eq 0) { $mainRef = 'master' }
      }
      $bAge = 0; $bBehind = 0; $bConf = 0
      if ($mainRef) {
        $base = & git -C $cwd merge-base HEAD $mainRef 2>$null
        if ($base) {
          $baseTs = & git -C $cwd show -s --format=%ct $base 2>$null
          if ($baseTs) { $bAge = [math]::Floor(([DateTimeOffset]::UtcNow.ToUnixTimeSeconds() - [long]$baseTs) / 86400) }
          $bBehind = [int](& git -C $cwd rev-list --count "HEAD..$mainRef" 2>$null)
          # Conflict radar: merge-tree exits 1 iff the merge would conflict (git >= 2.38)
          & git -C $cwd merge-tree --write-tree HEAD $mainRef 2>$null | Out-Null
          if ($LASTEXITCODE -eq 1) { $bConf = 1 }
        }
      }
      $ghp = @("$bAge", "$bBehind", "$bConf", $(if ($mainRef) { $mainRef } else { '-' }))
      Set-Content $ghCF -Value ($ghp -join ' ') -Encoding UTF8
    }
    try {
      if ($ghp[3] -ne '-') {
        if ([int]$ghp[0] -ge 3 -or [int]$ghp[1] -ge 10) { $M['branchAge'] = @{ days = $ghp[0]; behind = $ghp[1] } }
        if ($ghp[2] -eq '1') { $M['conflict'] = $true }
      }
    } catch {}
  }
}
if ($cwd -and (Test-Path $cwd) -and (Get-Command devradar -ErrorAction SilentlyContinue)) {
  # HEAD is already known from `git status --porcelain=v2` above (branch.oid);
  # asking `git rev-parse HEAD` again was one more process on every render.
  $headSha = if ($headOid -and $headOid -ne '(initial)') { $headOid } else { $null }
  $cacheKeyRaw = if ($headSha) { "$cwd|$headSha" } else { $cwd }
  $cacheKey = $cacheKeyRaw -replace '[\\/:*?"<>|]','_'
  $cacheFile = "$env:TEMP\claude-devradar-cache-$cacheKey.json"
  # Same split as the PR cache: an empty payload is a legitimate cached answer,
  # not a miss. Without the flag a repo devradar can't parse re-ran a full scan
  # on every render.
  $devradar = $null
  $drFresh = $false
  if (Test-Path $cacheFile) {
    try {
      $cache = Get-Content $cacheFile -Raw | ConvertFrom-Json
      $age = (Get-Date).ToUniversalTime() - ([datetime]$cache.timestamp).ToUniversalTime()
      if ($age.TotalSeconds -lt 600 -and $age.TotalSeconds -ge 0) { $devradar = $cache.data; $drFresh = $true }
    } catch {}
  }
  if (-not $drFresh) {
    try {
      $json = & devradar --format json "$cwd" 2>$null
      if ($json) { $devradar = $json | ConvertFrom-Json }
    } catch {}
    # Stamp the cache even when the scan yielded nothing, so a failing or slow
    # devradar is rate-limited too rather than retried every render.
    try {
      @{ timestamp = (Get-Date).ToUniversalTime().ToString('o'); data = $devradar } | ConvertTo-Json -Depth 10 | Set-Content $cacheFile -Encoding UTF8
    } catch {}
  }
  if ($devradar -and $devradar.summary.codeLines) {
    $fwList = $null
    if ($devradar.technologies.frameworks -and $devradar.technologies.frameworks.Count -gt 0) {
      $fwList = ($devradar.technologies.frameworks -join [char]0x00B7)
    } elseif ($devradar.byLanguage -and $devradar.byLanguage.Count -gt 0) {
      # No framework detected -> fall back to the dominant language
      $fwList = $devradar.byLanguage[0].language
    }
    if ($fwList) { $M['fw'] = $fwList }
    $M['loc'] = [int]$devradar.summary.codeLines
    $totalLines = [double]$devradar.summary.totalLines
    if ($totalLines -gt 0) {
      $M['codePct'] = [math]::Round(([double]$devradar.summary.codeLines / $totalLines) * 100)
    }
  }
}

# === LINE 4: Branding + daily widgets ======================================

$projDir = Join-Path $env:USERPROFILE '.claude\projects'
if (Test-Path $projDir) {
  # Widget: total output tokens across ALL sessions today (cached 5 min).
  # (Transcripts no longer carry per-message cost, so tokens are the honest sum.)
  $ctCF = "$env:TEMP\claudefy-tokens-today.txt"
  $ctRefresh = $true
  if (Test-Path $ctCF) {
    $ctAge = (Get-Date).ToUniversalTime() - (Get-Item $ctCF).LastWriteTimeUtc
    if ($ctAge.TotalSeconds -lt 300) { $ctRefresh = $false }
  }
  if ($ctRefresh) {
    $ctNew = 0L
    $midnight = (Get-Date).Date
    Get-ChildItem $projDir -Recurse -Filter '*.jsonl' -ErrorAction SilentlyContinue |
      Where-Object { $_.LastWriteTime -ge $midnight } | ForEach-Object {
        Select-String -Path $_.FullName -Pattern '"output_tokens":(\d+)' -AllMatches -ErrorAction SilentlyContinue |
          ForEach-Object { $_.Matches } | ForEach-Object { $ctNew += [long]$_.Groups[1].Value }
      }
    Set-Content $ctCF -Value $ctNew -Encoding UTF8
  }
  $ctSum = 0L
  try { $ctSum = [long](Get-Content $ctCF -Raw).Trim() } catch {}
  $M['tokToday'] = $ctSum

  # Widget: usage streak — consecutive days with Claude Code activity (cached 1h)
  $stCF = "$env:TEMP\claudefy-streak.txt"
  $stRefresh = $true
  if (Test-Path $stCF) {
    $stAge = (Get-Date).ToUniversalTime() - (Get-Item $stCF).LastWriteTimeUtc
    if ($stAge.TotalSeconds -lt 3600) { $stRefresh = $false }
  }
  if ($stRefresh) {
    $stDates = Get-ChildItem $projDir -Recurse -Filter '*.jsonl' -ErrorAction SilentlyContinue |
      Where-Object { $_.LastWriteTime -gt (Get-Date).AddDays(-40) } |
      ForEach-Object { $_.LastWriteTime.ToString('yyyy-MM-dd') } | Sort-Object -Unique
    $stNew = 0; $stI = 0
    while ($stI -lt 40) {
      $dd = (Get-Date).AddDays(-$stI).ToString('yyyy-MM-dd')
      if ($stDates -contains $dd) { $stNew++; $stI++ }
      elseif ($stI -eq 0) { $stI = 1 }   # today may have no finished write yet
      else { break }
    }
    Set-Content $stCF -Value $stNew -Encoding UTF8
  }
  $streak = 0
  try { $streak = [int](Get-Content $stCF -Raw).Trim() } catch {}
  $M['streak'] = $streak
}

# Widget: CPU / RAM usage. TTL sits just *below* the statusLine refreshInterval
# (10s) — the cache file is stamped partway through a run, so by the next tick
# its age reads a hair under 10s and an equal TTL would never expire.
$sysCF = "$env:TEMP\claudefy-sysstat.txt"
$sysRefresh = $true
if (Test-Path $sysCF) {
  $sysAge = (Get-Date).ToUniversalTime() - (Get-Item $sysCF).LastWriteTimeUtc
  if ($sysAge.TotalSeconds -lt 8) { $sysRefresh = $false }
}
if ($sysRefresh) {
  # Raw perf counters + a delta between renders, the same trick /proc/stat gives
  # us on Linux. Win32_Processor's LoadPercentage samples internally for a full
  # second (measured: ~1050ms) and Win32_OperatingSystem costs ~157ms, which
  # made this widget by far the most expensive thing on the line. The raw
  # counters answer in ~6ms and ~7ms. Total physical RAM never changes, so it
  # is carried in the cache file instead of being re-queried.
  # These counters run past 2^53, so [double] would round them and mangle the
  # delta — and would serialise as 1.34E+17. Keep them in [long] end to end.
  $prevIdle = 0L; $prevTime = 0L; $totalBytes = 0L
  if (Test-Path $sysCF) {
    try {
      $old = ((Get-Content $sysCF -Raw).Trim() -split '\s+')
      if ($old.Count -ge 5) {
        $prevIdle = [long]$old[0]; $prevTime = [long]$old[1]; $totalBytes = [long]$old[4]
      }
    } catch {}
  }
  $curIdle = 0L; $curTime = 0L; $cpuField = '-'; $ramField = '-'
  try {
    $pc = Get-CimInstance Win32_PerfRawData_PerfOS_Processor -Filter "Name='_Total'" -ErrorAction Stop
    $curIdle = [long]$pc.PercentIdleTime
    $curTime = [long]$pc.Timestamp_Sys100NS
    # The _Total instance is already averaged across cores — do NOT divide again.
    if ($prevTime -gt 0 -and $curTime -gt $prevTime) {
      $dTime = $curTime - $prevTime
      if ($dTime -gt 0) {
        $v = [math]::Round(100 - (($curIdle - $prevIdle) * 100.0 / $dTime))
        if ($v -lt 0) { $v = 0 }
        if ($v -gt 100) { $v = 100 }
        $cpuField = "$v"
      }
    }
  } catch {}
  try {
    if ($totalBytes -le 0) {
      $totalBytes = [long](Get-CimInstance Win32_ComputerSystem -ErrorAction Stop).TotalPhysicalMemory
    }
    $avail = [long](Get-CimInstance Win32_PerfRawData_PerfOS_Memory -ErrorAction Stop).AvailableBytes
    if ($totalBytes -gt 0) { $ramField = "$([math]::Round(($totalBytes - $avail) * 100.0 / $totalBytes))" }
  } catch {}
  Set-Content $sysCF -Value "$curIdle $curTime $cpuField $ramField $totalBytes" -Encoding UTF8
}
$sysRaw = ''
try { $sysRaw = ((Get-Content $sysCF -Raw).Trim()) } catch {}
if ($sysRaw) {
  $sysParts = $sysRaw -split '\s+'
  if ($sysParts.Count -ge 4) {
    # CPU stays blank until a second sample exists to diff against.
    if ($sysParts[2] -match '^\d+$') { $M['cpu'] = [int]$sysParts[2] }
    if ($sysParts[3] -match '^\d+$') { $M['ram'] = [int]$sysParts[3] }
  }
}

# ===========================================================================
# OUTPUT
# ===========================================================================
$style = Get-ClaudefyStyle
# Classic doesn't fit to a width, so it never pays for asking the console.
$out = if ($style -eq 'classic') { Render-Classic $M } else { Render-Lines $style $M (Get-Cols $Cols) }
[Console]::Out.Write(($out -join "`n"))
