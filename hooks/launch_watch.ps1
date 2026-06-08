# Opens the BUSHIDO Token Arena window if not already running.
# Called async from the SessionStart hook — no stdin needed.
# Real dedupe lives in token_live_watch.ps1 (a named mutex); the PID check
# here is a fast best-effort skip so we don't even spawn when one is alive.

$pidFile     = Join-Path $PSScriptRoot '.watcher_pid'
$watchScript = Join-Path $PSScriptRoot 'token_live_watch.ps1'

# Fast skip: is a previously launched watcher still alive?
if (Test-Path $pidFile) {
    $oldPid = Get-Content $pidFile -ErrorAction SilentlyContinue
    if ($oldPid) {
        $proc = Get-Process -Id ([int]$oldPid) -ErrorAction SilentlyContinue
        if ($null -ne $proc) { exit 0 }
    }
}

# Prefer Windows Terminal (truecolor + unicode); fall back to a plain console.
$launched = $false
$wtCmd = Get-Command wt -ErrorAction SilentlyContinue
if ($null -ne $wtCmd) {
    $proc = Start-Process $wtCmd.Source -ArgumentList @(
        '-w', 'new',
        '--title', 'BUSHIDO Token Arena',
        '--', 'powershell.exe', '-NoProfile', '-File', $watchScript
    ) -PassThru -WindowStyle Normal
    $launched = $true
}

if (-not $launched) {
    $proc = Start-Process powershell.exe -ArgumentList @(
        '-NoProfile', '-File', $watchScript
    ) -PassThru -WindowStyle Normal
}

if ($proc) { $proc.Id | Set-Content $pidFile -Encoding ascii }
