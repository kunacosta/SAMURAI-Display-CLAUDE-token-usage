# Claude Code — Token Usage Display
# Fires on the Stop hook. Reads the session transcript, tallies all
# token usage across every assistant turn, and prints a receipt.

param()

try {
    $raw = [Console]::In.ReadToEnd()
    $hookData = $raw | ConvertFrom-Json
} catch {
    exit 0
}

$transcriptPath = $hookData.transcript_path
if (-not $transcriptPath -or -not (Test-Path $transcriptPath)) { exit 0 }

# ── Tally tokens across every assistant message in the session ──────────────
$inputNew     = 0
$cacheHit     = 0
$cacheWrite   = 0
$outputTok    = 0
$turnCount    = 0

Get-Content $transcriptPath | ForEach-Object {
    try {
        $entry = $_ | ConvertFrom-Json
        if ($entry.type -eq "assistant" -and $entry.message -and $entry.message.usage) {
            $u = $entry.message.usage
            $inputNew   += [int]($u.input_tokens)
            $cacheHit   += [int]($u.cache_read_input_tokens)
            $cacheWrite += [int]($u.cache_creation_input_tokens)
            $outputTok  += [int]($u.output_tokens)
            $turnCount++
        }
    } catch {}
}

$total = $inputNew + $cacheHit + $cacheWrite + $outputTok
if ($total -eq 0) { exit 0 }

# ── Rank / roast based on total tokens ──────────────────────────────────────
$rank = switch ($true) {
    ($total -lt 3000)   { "BABY STEPS   | 'Hello world but make it AI'" }
    ($total -lt 10000)  { "LIGHT SNACK  | Clean session. Very dignified." }
    ($total -lt 30000)  { "SOLID EFFORT | You actually worked today." }
    ($total -lt 70000)  { "BIG BRAIN    | The model earned its keep." }
    ($total -lt 150000) { "CONTEXT HOG  | You love to chat, don't you." }
    ($total -lt 400000) { "SPICY UNIT   | Claude needs a break after this." }
    default             { "ABSOLUTE MAD | The 1M context window: used." }
}

# ── Cache efficiency ─────────────────────────────────────────────────────────
$cacheTotal  = $cacheHit + $cacheWrite
$cacheRatio  = if ($cacheTotal -gt 0) { [math]::Round($cacheHit / $cacheTotal * 100) } else { 0 }

# ── ASCII bar (width = 22 chars) ─────────────────────────────────────────────
function Bar {
    param([int]$val, [int]$max, [int]$width = 22)
    if ($max -le 0) { return ("░" * $width) }
    $filled = [math]::Min($width, [math]::Max(0, [math]::Round(($val / $max) * $width)))
    return ("█" * $filled) + ("░" * ($width - $filled))
}

$maxTok = [math]::Max(1, [math]::Max($inputNew, [math]::Max($cacheHit, [math]::Max($cacheWrite, $outputTok))))

# ── ANSI colours ─────────────────────────────────────────────────────────────
$E  = [char]27
$R  = "$E[0m"
$B  = "$E[1m"
$DIM = "$E[2m"
$YEL = "$E[93m"
$GRN = "$E[92m"
$CYN = "$E[96m"
$MAG = "$E[95m"
$BLU = "$E[94m"
$GRY = "$E[90m"

# ── Layout ───────────────────────────────────────────────────────────────────
$W    = 54   # inner width
$LINE = [string]::new([char]0x2500, $W)  # ─ repeated
$TL   = [char]0x256D  # ╭
$TR   = [char]0x256E  # ╮
$BL   = [char]0x2570  # ╰
$BR   = [char]0x256F  # ╯
$VB   = [char]0x2502  # │
$LT   = [char]0x251C  # ├
$RT   = [char]0x2524  # ┤

function Row {
    param([string]$content)
    # pad content to exactly $W chars then wrap with │
    $padded = $content.PadRight($W)
    # but PadRight counts ANSI codes as chars — strip them for length
    $visible = $content -replace '\x1b\[[0-9;]*m', ''
    $pad = $W - $visible.Length
    if ($pad -lt 0) { $pad = 0 }
    return "$VB $content$(' ' * $pad)$VB"
}

$ts   = Get-Date -Format "HH:mm:ss  ddd dd-MMM-yyyy"
$fmt  = { param($n) $n.ToString("N0") }

$fInput  = & $fmt $inputNew
$fCache  = & $fmt $cacheHit
$fWrite  = & $fmt $cacheWrite
$fOut    = & $fmt $outputTok
$fTotal  = & $fmt $total
$fTurns  = $turnCount

$barInput = Bar $inputNew   $maxTok
$barCache = Bar $cacheHit   $maxTok
$barWrite = Bar $cacheWrite $maxTok
$barOut   = Bar $outputTok  $maxTok

# ── Write live stats file for the watcher window ────────────────────────────
$statsFile = Join-Path $PSScriptRoot "token_stats.json"

# Per-turn burst = delta vs the previous Stop write. Read prior totals first so
# the arena window knows how hard THIS turn hit. A fresh burstId is the trigger
# the window watches for to fire the climax combo.
$prevTotal  = 0
$prevOutput = 0
$prevBurst  = 0
if (Test-Path $statsFile) {
    try {
        $old = Get-Content $statsFile -Raw -ErrorAction Stop | ConvertFrom-Json
        # Only treat as same session; a new session resets the burst baseline.
        if ($old.session_id -eq $hookData.session_id) {
            $prevTotal  = [int]$old.total
            $prevOutput = [int]$old.outputTok
        }
        if ($old.burstId) { $prevBurst = [int]$old.burstId }
    } catch {}
}
$lastTurnTokens = [math]::Max(0, $total - $prevTotal)
$lastTurnOutput = [math]::Max(0, $outputTok - $prevOutput)
$burstId        = $prevBurst + 1

@{
    status          = "idle"
    session_id      = $hookData.session_id
    cwd             = $hookData.cwd
    inputNew        = $inputNew
    cacheHit        = $cacheHit
    cacheWrite      = $cacheWrite
    outputTok       = $outputTok
    total           = $total
    cacheRatio      = $cacheRatio
    turnCount       = $turnCount
    rank            = $rank
    lastTurnTokens  = $lastTurnTokens
    lastTurnOutput  = $lastTurnOutput
    burstId         = $burstId
    timestamp       = (Get-Date -Format "HH:mm:ss")
} | ConvertTo-Json | Set-Content $statsFile -Encoding UTF8

# ── Inline receipt (in the Claude Code terminal) ─────────────────────────────
Write-Host ""
Write-Host "$CYN$B${TL}${LINE}${TR}$R"
Write-Host "$(Row "${B}${CYN}  CLAUDE CODE - TOKEN RECEIPT${R}")"
Write-Host "$(Row "${GRY}  $ts    Turns: $fTurns${R}")"
Write-Host "$CYN$B${LT}${LINE}${RT}$R"
Write-Host "$(Row "${YEL}  INPUT (new)   ${R}[${BLU}$barInput${R}]  ${B}$fInput${R}")"
Write-Host "$(Row "${GRN}  CACHE READ    ${R}[${GRN}$barCache${R}]  ${B}$fCache${R}")"
Write-Host "$(Row "${YEL}  CACHE WRITE   ${R}[${YEL}$barWrite${R}]  ${B}$fWrite${R}")"
Write-Host "$(Row "${MAG}  OUTPUT        ${R}[${MAG}$barOut${R}]  ${B}$fOut${R}")"
Write-Host "$CYN$B${LT}${LINE}${RT}$R"
Write-Host "$(Row "${B}  TOTAL        $fTotal tokens        Cache hit: ${cacheRatio}%${R}")"
Write-Host "$(Row "${GRY}  RANK  -  $rank${R}")"
Write-Host "$CYN$B${BL}${LINE}${BR}$R"
Write-Host ""
