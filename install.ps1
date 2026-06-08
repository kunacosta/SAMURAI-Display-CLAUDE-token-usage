# BUSHIDO // TOKEN ARENA — installer
# Copies hooks to ~/.claude/hooks/ (UTF-8 BOM) and patches settings.json.
# Run from the repo root: powershell -ExecutionPolicy Bypass -File install.ps1

$ErrorActionPreference = 'Stop'

$repoHooks   = Join-Path $PSScriptRoot 'hooks'
$claudeDir   = Join-Path $env:USERPROFILE '.claude'
$hooksDir    = Join-Path $claudeDir 'hooks'
$settingsFile= Join-Path $claudeDir 'settings.json'

# ── Step 1: Create hooks directory ──────────────────────────────────────────
if (-not (Test-Path $hooksDir)) {
    New-Item -ItemType Directory -Path $hooksDir -Force | Out-Null
    Write-Host "Created $hooksDir" -ForegroundColor Green
} else {
    Write-Host "Hooks directory exists: $hooksDir" -ForegroundColor DarkGray
}

# ── Step 2: Copy scripts with UTF-8 BOM ─────────────────────────────────────
# PowerShell 5.1 requires UTF-8 with BOM to parse box-drawing / block glyphs.
# git stores files without BOM, so we re-encode on copy.
$bom = [System.Text.UTF8Encoding]::new($true)
$scripts = @(
    'token_live_watch.ps1',
    'arena_assets.ps1',
    'token_display.ps1',
    'token_thinking.ps1',
    'launch_watch.ps1',
    'arena_test.ps1'
)
foreach ($name in $scripts) {
    $src = Join-Path $repoHooks $name
    $dst = Join-Path $hooksDir  $name
    if (-not (Test-Path $src)) {
        Write-Host "  MISSING: $src" -ForegroundColor Red
        continue
    }
    $content = [System.IO.File]::ReadAllText($src, [System.Text.Encoding]::UTF8)
    [System.IO.File]::WriteAllText($dst, $content, $bom)
    Write-Host "  Copied $name" -ForegroundColor Green
}

# ── Step 3: Patch settings.json ─────────────────────────────────────────────
# Build absolute hook command paths (backslash-escaped for JSON).
$launchCmd  = "powershell -NoProfile -NonInteractive -File $hooksDir\launch_watch.ps1"
$thinkCmd   = "powershell -NoProfile -NonInteractive -File $hooksDir\token_thinking.ps1"
$stopCmd    = "powershell -NoProfile -NonInteractive -File $hooksDir\token_display.ps1"

# Read existing settings or start fresh.
$settings = @{}
if (Test-Path $settingsFile) {
    try {
        $settings = Get-Content $settingsFile -Raw | ConvertFrom-Json
    } catch {
        Write-Host "  WARNING: Could not parse $settingsFile — starting fresh hooks block." -ForegroundColor Yellow
        $settings = [PSCustomObject]@{}
    }
} else {
    Write-Host "  No settings.json found — creating one." -ForegroundColor Yellow
}

# Ensure the hooks object exists.
if ($null -eq $settings.hooks) {
    $settings | Add-Member -NotePropertyName 'hooks' -NotePropertyValue ([PSCustomObject]@{}) -Force
}

function Add-HookEntry {
    param($eventName, $command, $async, $timeout)
    $entry = [PSCustomObject]@{
        type    = 'command'
        command = $command
        timeout = $timeout
    }
    if ($async) { $entry | Add-Member -NotePropertyName 'async' -NotePropertyValue $true }

    $wrapper = [PSCustomObject]@{
        matcher = ''
        hooks   = @($entry)
    }

    $existing = $settings.hooks.$eventName
    if ($null -eq $existing) {
        $settings.hooks | Add-Member -NotePropertyName $eventName -NotePropertyValue @($wrapper) -Force
        Write-Host "  Added $eventName hook" -ForegroundColor Green
    } else {
        # Don't add if a hook pointing to our script is already there.
        $alreadyThere = $false
        foreach ($w in $existing) {
            foreach ($h in $w.hooks) {
                if ($h.command -like "*launch_watch*" -or $h.command -like "*token_thinking*" -or $h.command -like "*token_display*") {
                    $alreadyThere = $true
                }
            }
        }
        if ($alreadyThere) {
            Write-Host "  $eventName hook already present — skipping" -ForegroundColor DarkGray
        } else {
            $settings.hooks.$eventName = @($existing) + @($wrapper)
            Write-Host "  Added $eventName hook" -ForegroundColor Green
        }
    }
}

Add-HookEntry 'SessionStart'      $launchCmd $true  10
Add-HookEntry 'UserPromptSubmit'  $thinkCmd  $false 5
Add-HookEntry 'Stop'              $stopCmd   $false 10

$settings | ConvertTo-Json -Depth 10 | Set-Content $settingsFile -Encoding UTF8
Write-Host "  Saved $settingsFile" -ForegroundColor Green

# ── Done ────────────────────────────────────────────────────────────────────
Write-Host ''
Write-Host 'Installation complete.' -ForegroundColor Cyan
Write-Host 'Restart Claude Code — the arena window will open automatically next session.' -ForegroundColor Cyan
Write-Host ''
Write-Host 'To test offline without spending tokens, open two terminals in:'
Write-Host "  $hooksDir"
Write-Host ''
Write-Host '  Terminal 1:  powershell -NoProfile -File token_live_watch.ps1'
Write-Host '  Terminal 2:  powershell -NoProfile -File arena_test.ps1 -Loop'
