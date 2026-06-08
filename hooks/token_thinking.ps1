# Fires on UserPromptSubmit — marks the live stats window as "thinking"
param()

try {
    $raw = [Console]::In.ReadToEnd()
    $hookData = $raw | ConvertFrom-Json
} catch { exit 0 }

$statsFile = Join-Path $PSScriptRoot "token_stats.json"

# Read existing stats so we keep last known counts visible
$existing = @{ inputNew=0; cacheHit=0; cacheWrite=0; outputTok=0; total=0; cacheRatio=0; turnCount=0; rank=""; cwd=""; lastTurnTokens=0; lastTurnOutput=0; burstId=0 }
if (Test-Path $statsFile) {
    try { $existing = Get-Content $statsFile -Raw | ConvertFrom-Json } catch {}
}

# Preserve the last burst id so flipping to "thinking" never re-triggers a climax.
$prevBurst = 0
if ($existing.burstId) { $prevBurst = [int]$existing.burstId }

@{
    status           = "thinking"
    session_id       = $hookData.session_id
    cwd              = if ($hookData.cwd) { $hookData.cwd } else { $existing.cwd }
    inputNew         = $existing.inputNew
    cacheHit         = $existing.cacheHit
    cacheWrite       = $existing.cacheWrite
    outputTok        = $existing.outputTok
    total            = $existing.total
    cacheRatio       = $existing.cacheRatio
    turnCount        = $existing.turnCount
    rank             = $existing.rank
    lastTurnTokens   = $existing.lastTurnTokens
    lastTurnOutput   = $existing.lastTurnOutput
    burstId          = $prevBurst
    thinkingStartedAt = (Get-Date -Format "HH:mm:ss")
    timestamp        = (Get-Date -Format "HH:mm:ss")
} | ConvertTo-Json | Set-Content $statsFile -Encoding UTF8
