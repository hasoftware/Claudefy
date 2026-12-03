#Requires -Version 7

<#
.SYNOPSIS
    Claudefy installer - make Claude Code yours.

.NOTES
    Author     : Hoang Anh Dev
    Admin      : HASOFTWARE
    Telegram   : https://t.me/hasoftware
    Repository : https://github.com/hasoftware/Claudefy

.DESCRIPTION
    All-in-one installer that customizes Claude Code on Windows:
      - JetBrainsMono Nerd Font (via winget)
      - A status line in one of five styles (classic, quiet, gauges, editor,
        capsules) showing where you are (folder, git, PR/CI, runtime), how much
        runway is left (context, 5h/7d quota, prompt cache, cost) and the rest
        (session, git health, DevRadar LOC, daily totals, CPU/RAM)
      - Stop hook: notification + quota alerts when Claude finishes
      - SessionStart hook: dynamic Windows Terminal tab title per project
      - Sequential-thinking MCP server (optional)
      - DevRadar code analyzer for Line 3 LOC widget (optional)
      - Sensible permission allowlist (~50 read-only commands)
      - Windows Terminal font configured to JetBrainsMono Nerd Font

    Safe to re-run: existing config files are backed up with .backup-<timestamp>.
    Existing settings.json fields are preserved; only our keys are merged in.

.PARAMETER Force
    Skip all confirmation prompts.

.PARAMETER SkipFont
    Don't install or configure the Nerd Font.

.PARAMETER SkipWindowsTerminal
    Don't modify Windows Terminal settings.json.

.PARAMETER SkipMCP
    Don't register MCP servers.

.PARAMETER SkipDevRadar
    Don't prompt to install DevRadar (Line 3 LOC widget will stay disabled until installed manually with `npm install -g @hasoftware/devradar`).

.PARAMETER Style
    Status line style: classic, quiet, gauges, editor or capsules. Skips the
    style prompt. Without it, a re-run keeps your current style, an upgrade from
    1.5.x keeps Classic, and a first install asks (showing a preview of each).

.EXAMPLE
    .\Install-Claudefy.ps1

.EXAMPLE
    .\Install-Claudefy.ps1 -Force -SkipFont
#>

[CmdletBinding()]
param(
    [switch]$Force,
    [switch]$SkipFont,
    [switch]$SkipWindowsTerminal,
    [switch]$SkipMCP,
    [switch]$SkipDevRadar,
    [ValidateSet('', 'classic', 'quiet', 'gauges', 'editor', 'capsules')]
    [string]$Style = ''
)

$ErrorActionPreference = 'Stop'
[Console]::OutputEncoding = [System.Text.UTF8Encoding]::new($false)
$OutputEncoding           = [System.Text.UTF8Encoding]::new($false)

# ============================================================================
# UI helpers
# ============================================================================
$script:TOTAL_STEPS = 8
$script:CURRENT_STEP = 0
$script:START_TIME = Get-Date
$script:WARNINGS = @()

$script:spinPs = $null
$script:spinRs = $null

function Start-Spin([string]$msg) {
    $script:spinLabel = $msg
    $script:spinRs = [runspacefactory]::CreateRunspace()
    $script:spinRs.Open()
    $script:spinPs = [powershell]::Create()
    $script:spinPs.Runspace = $script:spinRs
    [void]$script:spinPs.AddScript({
        param([string]$label)
        $f = [char[]]@(0x280B,0x2819,0x2839,0x2838,0x283C,0x2834,0x2826,0x2827,0x2807,0x280F)
        $i = 0
        try { [Console]::CursorVisible = $false } catch {}
        try {
            while ($true) {
                [Console]::Write("`r  {0} {1}   " -f $f[$i % 10], $label)
                [System.Threading.Thread]::Sleep(80)
                $i++
            }
        } catch {}
    }).AddArgument($msg)
    $script:spinHandle = $script:spinPs.BeginInvoke()
}

function Stop-Spin([string]$result, [bool]$ok = $true) {
    if ($script:spinPs) {
        try {
            $script:spinPs.Stop()
            $script:spinPs.Dispose()
            $script:spinRs.Close()
            $script:spinRs.Dispose()
        } catch {}
        $script:spinPs = $null
        $script:spinRs = $null
    }
    try { [Console]::CursorVisible = $true } catch {}
    [System.Threading.Thread]::Sleep(50)
    $e = [char]27
    [Console]::Write("$e[2K`r")
    if ($ok) {
        Write-Host "  $e[32m$([char]0x2713)$e[0m $result"
    } else {
        Write-Host "  $e[33m!$e[0m $result"
    }
}

function Stop-SpinWarn([string]$result) { Stop-Spin $result $false }

function Write-Detail([string]$msg) { Write-Host "      $msg" -ForegroundColor DarkGray }

function Write-Err([string]$msg) {
    if ($script:spinPs) { Stop-Spin $msg $false }
    else { Write-Host "  $([char]0x2717) $msg" -ForegroundColor Red }
}

function Confirm-Action([string]$msg, [string]$default = 'Y') {
    if ($Force) { return $true }
    $prompt = if ($default -eq 'Y') { "$msg [Y/n] " } else { "$msg [y/N] " }
    $answer = Read-Host -Prompt $prompt
    if (-not $answer) { $answer = $default }
    return $answer -match '^[Yy]'
}

function Backup-File([string]$path) {
    if (Test-Path $path) {
        $ts = Get-Date -Format 'yyyyMMdd-HHmmss'
        $backup = "$path.backup-$ts"
        Copy-Item -Path $path -Destination $backup -Force
    }
}

# ============================================================================
# Welcome
# ============================================================================
Write-Host ""
Write-Host "  $([char]0x2588)$([char]0x2588) " -NoNewline -ForegroundColor Cyan
Write-Host "Claudefy" -NoNewline -ForegroundColor White
Write-Host " - make Claude Code yours." -ForegroundColor DarkGray
Write-Host "     https://github.com/hasoftware/Claudefy" -ForegroundColor DarkGray
Write-Host ""
Write-Host "     Components to install:" -ForegroundColor DarkGray
Write-Host "     $([char]0x25C6) Statusline  $([char]0x25C6) Hooks  $([char]0x25C6) Font  $([char]0x25C6) MCP  $([char]0x25C6) DevRadar" -ForegroundColor DarkCyan
Write-Host ""

if (-not (Confirm-Action "  Proceed?")) {
    Write-Host "  Cancelled." -ForegroundColor Yellow
    exit 0
}

# ============================================================================
# 1. Pre-flight checks
# ============================================================================
Start-Spin "Checking requirements..."

if ($PSVersionTable.PSVersion.Major -lt 7) {
    Stop-Spin "PowerShell 7+ required. Install: winget install Microsoft.PowerShell" $false
    exit 1
}

$claudeCmd = Get-Command claude -ErrorAction SilentlyContinue
if (-not $claudeCmd) {
    Stop-Spin "Claude Code CLI not found. Install from https://claude.com/claude-code" $false
    exit 1
}

$gitCmd  = Get-Command git  -ErrorAction SilentlyContinue
$nodeCmd = Get-Command node -ErrorAction SilentlyContinue
$ghCmd   = Get-Command gh   -ErrorAction SilentlyContinue
$wingetCmd = Get-Command winget -ErrorAction SilentlyContinue

$warnings = @()
if (-not $gitCmd)  { $warnings += "git not found" }
if (-not $nodeCmd) { $warnings += "node not found" }
if (-not $ghCmd)   { $warnings += "gh not found" }

$claudeDir = Join-Path $env:USERPROFILE '.claude'
if (-not (Test-Path $claudeDir)) { New-Item -ItemType Directory -Path $claudeDir | Out-Null }

$tools = @("pwsh $($PSVersionTable.PSVersion)", "claude")
if ($gitCmd)  { $tools += "git" }
if ($nodeCmd) { $tools += "node" }
if ($ghCmd)   { $tools += "gh" }
Stop-Spin "Pre-flight — $($tools -join ', ')"
if ($warnings.Count -gt 0) {
    foreach ($w in $warnings) { Write-Detail "  ! $w" }
}

# ============================================================================
# 2. Install JetBrainsMono Nerd Font
# ============================================================================
Start-Spin "Installing Nerd Font..."
if ($SkipFont) {
    Stop-Spin "Nerd Font — skipped" $false
} else {
    $hasNerdFont = $false
    try {
        $shellApp = New-Object -ComObject Shell.Application
        $fontsFolder = $shellApp.NameSpace(0x14)
        $fonts = @($fontsFolder.Items() | ForEach-Object { $_.Name })
        $hasNerdFont = ($fonts | Where-Object { $_ -match 'JetBrainsMono.*Nerd' }).Count -gt 0
    } catch {}

    if ($hasNerdFont) {
        Stop-Spin "Nerd Font — already installed"
    } elseif ($wingetCmd) {
        Stop-Spin "Nerd Font — installing via winget..." $true
        & winget install DEVCOM.JetBrainsMonoNerdFont --silent --accept-source-agreements --accept-package-agreements | Out-Null
        if ($LASTEXITCODE -ne 0) { Write-Detail "  ! winget returned $LASTEXITCODE" }
    } else {
        Stop-Spin "Nerd Font — winget not available, install manually" $false
    }
}

# ============================================================================
# 3. Write helper scripts (statusline, notify-stop, set-title)
# ============================================================================
Start-Spin "Writing helper scripts..."

# --- statusline-command.ps1 -----------------------------------------------
# Shipped as its own file (windows/lib) so it can be edited and tested directly,
# like lib/ on Linux and macOS.
$statuslineSrc = Join-Path $PSScriptRoot 'lib\statusline-command.ps1'
if (-not (Test-Path $statuslineSrc)) {
    Stop-Spin "lib\statusline-command.ps1 not found next to the installer" $false
    exit 1
}
$statuslinePath = Join-Path $claudeDir 'statusline-command.ps1'
# Remembered for step 8: a status line already here means this is an upgrade.
$hadStatusline = Test-Path $statuslinePath
Backup-File $statuslinePath
Copy-Item -Path $statuslineSrc -Destination $statuslinePath -Force

# --- notify-stop.ps1 ------------------------------------------------------
$NOTIFY_PS1 = @'
$ErrorActionPreference = 'SilentlyContinue'
[Console]::OutputEncoding = [System.Text.UTF8Encoding]::new($false)

$raw = [Console]::In.ReadToEnd()
$d = try { $raw | ConvertFrom-Json } catch { $null }

# Thresholds — edit freely
$T_5H        = 80
$T_7D        = 80
$T_OPUS_7D   = 80
$T_CONTEXT   = 10
$T_COST_USD  = 5.0

# Save session stats
$statsFile = Join-Path $env:USERPROFILE '.claude\claudefy-stats.jsonl'
try {
  $project = if ($d.workspace.current_dir) { Split-Path -Leaf $d.workspace.current_dir }
             elseif ($d.cwd) { Split-Path -Leaf $d.cwd }
             else { 'unknown' }
  $tp = $d.transcript_path
  $turns = 0
  if ($tp -and (Test-Path $tp)) {
    $turns = (Select-String -Path $tp -Pattern '"type":"user"' -SimpleMatch | Measure-Object).Count
  }
  $stat = [ordered]@{
    ts       = (Get-Date).ToUniversalTime().ToString('o')
    sid      = $d.session_id
    project  = $project
    model    = if ($d.model.id) { $d.model.id } elseif ($d.model) { "$($d.model)" } else { 'unknown' }
    cost     = if ($null -ne $d.cost.total_cost_usd) { [math]::Round([double]$d.cost.total_cost_usd, 4) } else { 0 }
    dur_ms   = if ($null -ne $d.cost.total_duration_ms) { [long]$d.cost.total_duration_ms } else { 0 }
    lines_add = if ($null -ne $d.cost.total_lines_added) { [int]$d.cost.total_lines_added } else { 0 }
    lines_rm  = if ($null -ne $d.cost.total_lines_removed) { [int]$d.cost.total_lines_removed } else { 0 }
    tok_in   = if ($null -ne $d.context_window.total_input_tokens) { [long]$d.context_window.total_input_tokens } else { 0 }
    tok_out  = if ($null -ne $d.context_window.total_output_tokens) { [long]$d.context_window.total_output_tokens } else { 0 }
    turns    = $turns
  }
  $stat | ConvertTo-Json -Compress | Add-Content -Path $statsFile -Encoding UTF8
} catch {}

$warnings = @()
$fh = $d.rate_limits.five_hour.used_percentage
if ($null -ne $fh -and [double]$fh -ge $T_5H)        { $warnings += ("5h quota {0:N0}%" -f [double]$fh) }
$sd = $d.rate_limits.seven_day.used_percentage
if ($null -ne $sd -and [double]$sd -ge $T_7D)        { $warnings += ("7d quota {0:N0}%" -f [double]$sd) }
$op = $d.rate_limits.seven_day_opus.used_percentage
if ($null -ne $op -and [double]$op -ge $T_OPUS_7D)   { $warnings += ("Opus 7d {0:N0}%" -f [double]$op) }
$ctx = $d.context_window.remaining_percentage
if ($null -ne $ctx -and [double]$ctx -le $T_CONTEXT) { $warnings += ("Context only {0:N0}% left" -f [double]$ctx) }
$cost = $d.cost.total_cost_usd
if ($null -ne $cost -and [double]$cost -ge $T_COST_USD) { $warnings += ("Cost `${0:N2}" -f [double]$cost) }

$project = if ($d.workspace.current_dir) { Split-Path -Leaf $d.workspace.current_dir }
           elseif ($d.cwd) { Split-Path -Leaf $d.cwd }
           else { 'Claude' }

if ($warnings.Count -gt 0) {
  $msg = "[!] $project - " + ($warnings -join '; ')
  $beepCount = 3
} else {
  $msg = "$project - Claude is ready"
  $beepCount = 1
}

$esc = [char]27
$bel = [char]7
$osc9  = "${esc}]9;${msg}${bel}"
$bells = $bel * $beepCount
$seq   = "${osc9}${bells}"

@{ terminalSequence = $seq } | ConvertTo-Json -Compress
'@

$notifyPath = Join-Path $claudeDir 'notify-stop.ps1'
Backup-File $notifyPath
Set-Content -Path $notifyPath -Value $NOTIFY_PS1 -Encoding UTF8

# --- set-title.ps1 --------------------------------------------------------
$SETTITLE_PS1 = @'
$ErrorActionPreference = 'SilentlyContinue'
[Console]::OutputEncoding = [System.Text.UTF8Encoding]::new($false)

$raw = [Console]::In.ReadToEnd()

# Optional debug: uncomment to capture full JSON for inspection
# $raw | Out-File -Encoding utf8 "$env:TEMP\claude-sessionstart-input.json"

$d = try { $raw | ConvertFrom-Json } catch { $null }

$esc = [char]27
$bel = [char]7

$project = if ($d.cwd) { Split-Path -Leaf $d.cwd }
           elseif ($d.workspace.current_dir) { Split-Path -Leaf $d.workspace.current_dir }
           else { 'Claude' }
$title = "$project - Claude Code"

$seq = "${esc}]2;${title}${bel}"
@{ terminalSequence = $seq } | ConvertTo-Json -Compress
'@

$titlePath = Join-Path $claudeDir 'set-title.ps1'
Backup-File $titlePath
Set-Content -Path $titlePath -Value $SETTITLE_PS1 -Encoding UTF8
Stop-Spin "Helper scripts — 3 files written"

# ============================================================================
# 4. Merge Claude Code settings.json
# ============================================================================
Start-Spin "Merging settings..."

$settingsPath = Join-Path $claudeDir 'settings.json'
Backup-File $settingsPath

# Convert paths to forward slashes for JSON
$slPath  = $statuslinePath -replace '\\','/'
$ntPath  = $notifyPath    -replace '\\','/'
$ttPath  = $titlePath     -replace '\\','/'

# Load existing settings
$settings = [ordered]@{}
if (Test-Path $settingsPath) {
    try {
        $existing = Get-Content $settingsPath -Raw | ConvertFrom-Json -AsHashtable
        if ($existing) { $settings = [ordered]@{}; foreach ($k in $existing.Keys) { $settings[$k] = $existing[$k] } }
    } catch { }
}

# statusLine — replace.
#
# Deliberately no `refreshInterval`. Claude Code runs this command through Git
# Bash, so every render costs three processes: bash -> pwsh -> conhost. A timer
# pays that toll forever, in every open session at once: measured on a machine
# with six sessions, a 10s interval produced ~156 processes a minute purely to
# redraw a status bar that nobody was looking at. Event-driven renders already
# fire every couple of seconds while you work, which is when the numbers matter
# — they only go stale once you walk away.
#
# To trade that back for a live clock/load readout, add "refreshInterval": <s>
# here yourself, and keep in mind the cost multiplies by concurrent sessions.
$prevRefresh = $null
try {
    if ($settings.Contains('statusLine') -and $settings['statusLine']) {
        $prevRefresh = $settings['statusLine']['refreshInterval']
    }
} catch {}
$settings['statusLine'] = [ordered]@{
    type    = 'command'
    command = "pwsh -NoProfile -File `"$slPath`""
}
# Carried over rather than clobbered — opting in shouldn't be undone by the
# next re-run of the installer.
if ($prevRefresh) { $settings['statusLine']['refreshInterval'] = $prevRefresh }

# hooks — set ours (SessionStart + Stop), preserve other event hooks
if (-not $settings.Contains('hooks')) { $settings['hooks'] = [ordered]@{} }
$settings['hooks']['SessionStart'] = @(
    [ordered]@{
        matcher = ''
        hooks   = @(
            [ordered]@{ type = 'command'; command = "pwsh -NoProfile -File `"$ttPath`"" }
        )
    }
)
$settings['hooks']['Stop'] = @(
    [ordered]@{
        matcher = ''
        hooks   = @(
            [ordered]@{ type = 'command'; command = "pwsh -NoProfile -File `"$ntPath`"" }
        )
    }
)

# permissions.allow — additive merge with existing
$kitAllows = @(
    "Bash(git push:*)", "Bash(git push origin main)", "Bash(git push origin *)",
    "Bash(ls:*)", "Bash(pwd)", "Bash(cat:*)", "Bash(head:*)", "Bash(tail:*)",
    "Bash(file:*)", "Bash(wc:*)", "Bash(echo:*)", "Bash(date:*)", "Bash(which:*)",
    "Bash(env)", "Bash(printenv:*)",
    "Bash(git status:*)", "Bash(git log:*)", "Bash(git diff:*)",
    "Bash(git branch:*)", "Bash(git remote:*)", "Bash(git show:*)",
    "Bash(git fetch:*)", "Bash(git rev-parse:*)", "Bash(git rev-list:*)",
    "Bash(git symbolic-ref:*)", "Bash(git config --get:*)",
    "Bash(git stash list:*)", "Bash(git tag:*)", "Bash(git blame:*)",
    "Bash(git ls-files:*)", "Bash(git describe:*)",
    "Bash(node --version)", "Bash(npm --version)", "Bash(npm ls:*)",
    "Bash(npm run test:*)", "Bash(npm test:*)",
    "Bash(python --version)", "Bash(python -V)", "Bash(pip list:*)", "Bash(pip show:*)",
    "Bash(pwsh --version)", "Bash(git --version)", "Bash(gh --version)",
    "Bash(go version)", "Bash(cargo --version)", "Bash(rustc --version)",
    "Bash(gh pr list:*)", "Bash(gh pr view:*)", "Bash(gh pr diff:*)",
    "Bash(gh issue list:*)", "Bash(gh issue view:*)",
    "Bash(gh repo view:*)", "Bash(gh api repos:*)",
    "PowerShell(Get-Content:*)", "PowerShell(Get-ChildItem:*)",
    "PowerShell(Get-Command:*)", "PowerShell(Test-Path:*)",
    "PowerShell(Get-Date:*)", "PowerShell(Get-Item:*)",
    "PowerShell(Select-Object:*)", "PowerShell(Measure-Object:*)",
    "PowerShell(Get-Process:*)", "PowerShell(Get-Service:*)"
)

if (-not $settings.Contains('permissions')) { $settings['permissions'] = [ordered]@{ allow = @() } }
if (-not $settings['permissions'].Contains('allow')) { $settings['permissions']['allow'] = @() }

$allowSet = [System.Collections.Generic.HashSet[string]]::new()
foreach ($a in $settings['permissions']['allow']) { [void]$allowSet.Add($a) }
foreach ($a in $kitAllows) { [void]$allowSet.Add($a) }
$settings['permissions']['allow'] = @($allowSet) | Sort-Object

# Write back
$settings | ConvertTo-Json -Depth 20 | Set-Content -Path $settingsPath -Encoding UTF8
$allowCount = $settings['permissions']['allow'].Count
Stop-Spin "Settings merged — $allowCount allow entries"

# ============================================================================
# 5. Windows Terminal — set font to JetBrainsMono Nerd Font
# ============================================================================
Start-Spin "Configuring Windows Terminal..."
if ($SkipWindowsTerminal) {
    Stop-Spin "Windows Terminal — skipped" $false
} else {
    $wtPaths = @(
        "$env:LOCALAPPDATA\Packages\Microsoft.WindowsTerminal_8wekyb3d8bbwe\LocalState\settings.json",
        "$env:LOCALAPPDATA\Packages\Microsoft.WindowsTerminalPreview_8wekyb3d8bbwe\LocalState\settings.json",
        "$env:LOCALAPPDATA\Microsoft\Windows Terminal\settings.json"
    )
    $wtPath = $wtPaths | Where-Object { Test-Path $_ } | Select-Object -First 1

    if (-not $wtPath) {
        Stop-Spin "Windows Terminal — not detected, set font manually" $false
    } else {
        Backup-File $wtPath
        try {
            $wt = Get-Content $wtPath -Raw | ConvertFrom-Json -AsHashtable
            if (-not $wt.Contains('profiles')) { $wt['profiles'] = [ordered]@{} }
            if (-not $wt['profiles'].Contains('defaults')) { $wt['profiles']['defaults'] = [ordered]@{} }
            if (-not $wt['profiles']['defaults'].Contains('font')) {
                $wt['profiles']['defaults']['font'] = [ordered]@{ face = 'JetBrainsMono Nerd Font' }
            } else {
                $wt['profiles']['defaults']['font']['face'] = 'JetBrainsMono Nerd Font'
            }
            $wt | ConvertTo-Json -Depth 30 | Set-Content -Path $wtPath -Encoding UTF8
            Stop-Spin "Windows Terminal — font configured"
        } catch {
            Stop-Spin "Windows Terminal — failed: $_" $false
        }
    }
}

# ============================================================================
# 6. MCP server (sequential-thinking)
# ============================================================================
Start-Spin "Setting up MCP server..."
if ($SkipMCP) {
    Stop-Spin "MCP server — skipped" $false
} elseif (-not $nodeCmd) {
    Stop-Spin "MCP server — node not found, skipping" $false
} else {
    $current = & claude mcp list 2>&1
    if ($current -match 'sequential-thinking') {
        Stop-Spin "MCP server — already configured"
    } else {
        try {
            & claude mcp add sequential-thinking --scope user -- npx -y '@modelcontextprotocol/server-sequential-thinking' 2>&1 | Out-Null
            Stop-Spin "MCP server — sequential-thinking added"
        } catch {
            Stop-Spin "MCP server — failed: $_" $false
        }
    }
}

# ============================================================================
# 7. DevRadar (optional — powers Line 3 LOC widget)
# ============================================================================
if ($SkipDevRadar) {
    Start-Spin "DevRadar..."
    Stop-Spin "DevRadar — skipped" $false
} else {
    $devradarCmd = Get-Command devradar -ErrorAction SilentlyContinue
    if ($devradarCmd) {
        Start-Spin "DevRadar..."
        Stop-Spin "DevRadar — already installed"
    } elseif (-not $nodeCmd) {
        Start-Spin "DevRadar..."
        Stop-Spin "DevRadar — npm not available" $false
    } else {
        Write-Host ""
        Write-Host "  ? " -NoNewline -ForegroundColor Cyan
        Write-Host "DevRadar powers Line 3 (LOC, frameworks). Install globally?" -ForegroundColor White
        if (Confirm-Action "   ") {
            Start-Spin "Installing DevRadar..."
            & npm install -g @hasoftware/devradar 2>&1 | Out-Null
            if ($LASTEXITCODE -eq 0) {
                Stop-Spin "DevRadar — installed"
            } else {
                Stop-Spin "DevRadar — npm failed, install manually" $false
            }
        } else {
            Start-Spin "DevRadar..."
            Stop-Spin "DevRadar — skipped (install later: npm i -g devradar)" $false
        }
    }
}

# ============================================================================
# 8. Statusline style
# ============================================================================
# A re-run keeps the style you picked; an upgrade from 1.5.x (a status line
# already installed, no claudefy.json yet) keeps the Classic look you had. Only
# a first install asks, and the previews are drawn by the status line itself.
$cfgPath = Join-Path $claudeDir 'claudefy.json'
$styleNames = @('classic', 'quiet', 'gauges', 'editor', 'capsules')
$curStyle = $null
if (Test-Path $cfgPath) { try { $curStyle = "$((Get-Content $cfgPath -Raw | ConvertFrom-Json).style)".ToLower() } catch {} }
$setStyle = $null; $why = ''
if ($Style)                             { $setStyle = $Style;    $why = 'set by -Style' }
elseif ($styleNames -contains $curStyle) { $setStyle = $curStyle; $why = 'kept' }
elseif ($hadStatusline)                  { $setStyle = 'classic'; $why = 'upgrade keeps your current look' }
elseif ($Force)                          { $setStyle = 'classic'; $why = 'default' }

if ($setStyle) {
    $cfg = [ordered]@{}
    if (Test-Path $cfgPath) { try { (Get-Content $cfgPath -Raw | ConvertFrom-Json).PSObject.Properties | ForEach-Object { $cfg[$_.Name] = $_.Value } } catch {} }
    $cfg['style'] = $setStyle
    $cfg | ConvertTo-Json | Set-Content $cfgPath -Encoding UTF8
    Start-Spin "Statusline style..."
    Stop-Spin "Statusline style — $setStyle ($why)"
    if ($why -like 'upgrade*') { Write-Detail "  New: 4 more styles to choose from — Claudefy menu > Statusline style" }
} else {
    Write-Host ""
    Write-Host "  ? " -NoNewline -ForegroundColor Cyan
    Write-Host "Pick a look for the status line" -ForegroundColor White
    & $statuslinePath -Pick
}

# ============================================================================
# 9. Done
# ============================================================================
$elapsed = ((Get-Date) - $script:START_TIME).TotalSeconds
$elapsed = [math]::Round($elapsed, 1)

Write-Host ""
Write-Host ("  " + [string][char]0x2501 * 45) -ForegroundColor DarkCyan
Write-Host ""
Write-Host "  $([char]0x2705) " -NoNewline
Write-Host "All $script:TOTAL_STEPS steps completed" -NoNewline -ForegroundColor Green
Write-Host " in ${elapsed}s" -ForegroundColor DarkGray
Write-Host ""
Write-Host "  $([char]0x2192) " -NoNewline -ForegroundColor Cyan
Write-Host "Close & reopen terminal, then run " -NoNewline
Write-Host "claude" -ForegroundColor Cyan
Write-Host ""
Write-Host "     Change the status line style any time: Claudefy menu > Statusline style" -ForegroundColor DarkGray
Write-Host "     Backups saved with .backup-<timestamp> suffix" -ForegroundColor DarkGray
Write-Host "     Telegram: t.me/hasoftware  |  github.com/hasoftware/Claudefy" -ForegroundColor DarkGray
Write-Host ""
