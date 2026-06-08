# ════════════════════════════════════════════════════════════════════════════
#  BUSHIDO // TOKEN ARENA  —  offline test harness
#  Fakes thinking -> burst -> idle cycles at every tier (incl. the boss) by
#  writing token_stats.json, so you can watch the whole show WITHOUT spending
#  real tokens.
#
#  Usage:  open TWO terminals in this folder, then run:
#     1)  powershell -NoProfile -File token_live_watch.ps1     (the arena)
#     2)  powershell -NoProfile -File arena_test.ps1           (this driver)
#  Flags:  -Loop  repeat forever    -Fast  shorter pauses
# ════════════════════════════════════════════════════════════════════════════
param([switch]$Loop, [switch]$Fast)

$statsFile = Join-Path $PSScriptRoot 'token_stats.json'
$chargeMs  = if ($Fast) { 900 }  else { 2000 }
$settleMs  = if ($Fast) { 1800 } else { 3500 }

# Per-turn bursts to demo, smallest -> biggest (last one is boss-tier overkill).
$bursts = @(2000, 8000, 20000, 50000, 120000, 250000, 650000)

function Rank-For { param([int]$t)
    if ($t -lt 3000)   { 'BABY STEPS' }
    elseif ($t -lt 10000)  { 'LIGHT SNACK' }
    elseif ($t -lt 30000)  { 'SOLID EFFORT' }
    elseif ($t -lt 70000)  { 'BIG BRAIN' }
    elseif ($t -lt 150000) { 'CONTEXT HOG' }
    elseif ($t -lt 400000) { 'SPICY UNIT' }
    else { 'ABSOLUTE MAD' }
}

$total = 0; $turn = 0; $burstId = 100
function Write-Stats {
    param([string]$status,[int]$lastTurn)
    $out   = [int]($total * 0.18)
    $cread = [int]($total * 0.55)
    $cwrite= [int]($total * 0.12)
    $inp   = [math]::Max(0, $total - $out - $cread - $cwrite)
    $ctot  = $cread + $cwrite
    $cratio= if ($ctot -gt 0) { [int]([math]::Round($cread / $ctot * 100)) } else { 0 }
    @{
        status         = $status
        session_id     = 'arena-test'
        cwd            = 'C:\demo\token-arena'
        inputNew       = $inp
        cacheHit       = $cread
        cacheWrite     = $cwrite
        outputTok      = $out
        total          = $total
        cacheRatio     = $cratio
        turnCount      = $turn
        rank           = (Rank-For $total)
        lastTurnTokens = $lastTurn
        lastTurnOutput = [int]($lastTurn * 0.2)
        burstId        = $burstId
        timestamp      = (Get-Date -Format 'HH:mm:ss')
    } | ConvertTo-Json | Set-Content $statsFile -Encoding UTF8
}

Write-Host 'Token Arena test driver — make sure token_live_watch.ps1 is open in another window.'
Write-Host 'Ctrl+C here to stop.' -ForegroundColor DarkGray
Write-Host ''

# start calm
Write-Stats 'idle' 0

do {
    foreach ($b in $bursts) {
        # CHARGING (Claude "thinking") — intensity not yet known
        Write-Stats 'thinking' 0
        Write-Host ("  charging...        (next burst: {0,8:N0} tok)" -f $b) -ForegroundColor Cyan
        Start-Sleep -Milliseconds $chargeMs

        # FINISH — new burst fires the climax
        $total  += $b
        $turn    += 1
        $burstId += 1
        Write-Stats 'idle' $b
        $bossNote = if ($total -ge 150000) { '  [BOSS ACTIVE]' } else { '' }
        Write-Host ("  STRIKE! turn {0,2}  burst {1,8:N0}  total {2,9:N0}  rank {3}{4}" -f `
            $turn, $b, $total, (Rank-For $total), $bossNote) -ForegroundColor Yellow
        Start-Sleep -Milliseconds $settleMs
    }
    if ($Loop) { Write-Host ''; Write-Host '  --- looping ---' -ForegroundColor DarkGray }
} while ($Loop)

Write-Host ''
Write-Host 'Demo complete. The arena is now idle.' -ForegroundColor Green
