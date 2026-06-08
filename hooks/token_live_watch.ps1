# ════════════════════════════════════════════════════════════════════════════
#  BUSHIDO // TOKEN ARENA  —  live game-engine token monitor
#  Run in its own terminal window (auto-launched by launch_watch.ps1).
#  Reads token_stats.json (written by the Claude Code hooks) and renders a
#  skull-ronin fighting game whose combo intensity = each turn's token burst.
#
#  Loop:  IDLE  --(status=thinking)-->  CHARGING  --(new burstId)-->  CLIMAX
#         CLIMAX decays back to CHARGING/IDLE.
# ════════════════════════════════════════════════════════════════════════════

$ErrorActionPreference = 'Stop'

# Single-instance guard: if an arena is already running, bow out silently.
$createdNew = $false
$mutex = New-Object System.Threading.Mutex($true, 'Global\BushidoTokenArena', [ref]$createdNew)
if (-not $createdNew) { return }

. (Join-Path $PSScriptRoot 'arena_assets.ps1')
$statsFile = Join-Path $PSScriptRoot 'token_stats.json'

# ── Best-effort: enable ANSI/VT processing (needed for conhost; WT already on) ─
try {
    Add-Type -ErrorAction SilentlyContinue -Namespace Win32 -Name VT -MemberDefinition @'
[DllImport("kernel32.dll", SetLastError=true)] public static extern IntPtr GetStdHandle(int n);
[DllImport("kernel32.dll", SetLastError=true)] public static extern bool GetConsoleMode(IntPtr h, out uint m);
[DllImport("kernel32.dll", SetLastError=true)] public static extern bool SetConsoleMode(IntPtr h, uint m);
'@
    $h = [Win32.VT]::GetStdHandle(-11)
    $m = 0; [void][Win32.VT]::GetConsoleMode($h, [ref]$m)
    [void][Win32.VT]::SetConsoleMode($h, $m -bor 0x0004)
} catch {}

# ── Canvas ─────────────────────────────────────────────────────────────────────
$W = 62; $H = 22
$cells = New-Object 'char[]'  ($W * $H)
$colk  = New-Object 'string[]'($W * $H)
$rnd   = [System.Random]::new()

function Clear-Canvas {
    for ($i = 0; $i -lt $cells.Length; $i++) { $cells[$i] = ' '; $colk[$i] = $null }
}
function P {
    param([int]$x,[int]$y,[char]$ch,[string]$col)
    if ($x -lt 0 -or $x -ge $W -or $y -lt 0 -or $y -ge $H) { return }
    $i = $y * $W + $x; $cells[$i] = $ch; $colk[$i] = $col
}
function PStr {
    param([int]$x,[int]$y,[string]$s,[string]$col)
    for ($k = 0; $k -lt $s.Length; $k++) { P ($x + $k) $y $s[$k] $col }
}
function PSprite {
    param([int]$x,[int]$y,[string[]]$rows,[string]$col)
    for ($r = 0; $r -lt $rows.Count; $r++) {
        $row = $rows[$r]
        for ($c = 0; $c -lt $row.Length; $c++) {
            $ch = $row[$c]
            if ($ch -ne ' ') { P ($x + $c) ($y + $r) $ch $col }
        }
    }
}

# ── Geometry ───────────────────────────────────────────────────────────────────
$playTop = 2; $playBot = 13       # playfield rows
$roninX  = 3;  $roninY = 7        # sprite origin (rows 7..12)
$bladeX  = $roninX + $RoninW       # ~ hit line
$inRange = $bladeX + 4

# ── Game state ─────────────────────────────────────────────────────────────────
$state        = 'IDLE'
$frame        = 0
$enemies      = New-Object System.Collections.ArrayList
$sparks       = New-Object System.Collections.ArrayList
$floats       = New-Object System.Collections.ArrayList
$embers       = New-Object System.Collections.ArrayList
$climaxFrames = 0
$curTier      = $BurstTiers[0]
$shake        = 0.0
$rage         = 0.0
$rageTarget   = 0.0
$calloutText  = ''
$calloutFrames= 0
$comboCount   = 0
$bossHp       = 1.0
$bossActive   = $false
$bossFlash    = 0

# Stats mirror
$Stats = @{ status='idle'; total=0; inputNew=0; cacheHit=0; cacheWrite=0; outputTok=0;
        cacheRatio=0; turnCount=0; rank='—'; lastTurnTokens=0; burstId=0; cwd='';
        timestamp='--:--:--' }
$seenBurst = -1
$lastMod   = [datetime]::MinValue

function Read-Stats {
    if (-not (Test-Path $statsFile)) { return }
    $m = (Get-Item $statsFile).LastWriteTime
    if ($m -le $script:lastMod) { return }
    $script:lastMod = $m
    try {
        $j = Get-Content $statsFile -Raw -ErrorAction Stop | ConvertFrom-Json
    } catch { return }
    foreach ($k in @('status','total','inputNew','cacheHit','cacheWrite','outputTok',
                     'cacheRatio','turnCount','rank','lastTurnTokens','burstId','cwd','timestamp')) {
        if ($null -ne $j.$k) { $script:Stats[$k] = $j.$k }
    }
}

function Spawn-Enemies {
    param([int]$n)
    $n = [math]::Min($n, 34)
    for ($i = 0; $i -lt $n; $i++) {
        [void]$enemies.Add(@{
            x  = [double]($rnd.Next($inRange + 6, $W - 2))
            y  = $rnd.Next($playTop, $playBot + 1)
            vx = -(0.5 + $rnd.NextDouble() * 1.3)
            g  = $EnemyGlyphs[$rnd.Next($EnemyGlyphs.Count)]
            hit= 0
        })
    }
}
function Spawn-Sparks {
    param([int]$x,[int]$y,[int]$n,[string]$col)
    for ($i = 0; $i -lt $n; $i++) {
        [void]$sparks.Add(@{
            x=[double]$x; y=[double]$y
            vx=($rnd.NextDouble()*2.4 - 0.6); vy=($rnd.NextDouble()*1.8 - 0.9)
            life=$rnd.Next(4,9); g=$SparkGlyphs[$rnd.Next($SparkGlyphs.Count)]; c=$col
        })
    }
}
function Spawn-Float {
    param([int]$x,[int]$y,[string]$text,[string]$col,[int]$life=14)
    [void]$floats.Add(@{ x=[double]$x; y=[double]$y; text=$text; life=$life; c=$col })
}

function Trigger-Climax {
    param([int]$burst,[int]$sessionTotal)
    $t = Get-BurstTier $burst
    $script:curTier       = $t
    $script:state         = 'CLIMAX'
    $script:climaxFrames  = ($t.flurry * 3) + 12
    $script:shake         = [double]$t.shake
    $script:rageTarget    = [double]$t.rage
    $script:calloutText   = $t.callout
    $script:calloutFrames = $script:climaxFrames
    Spawn-Enemies $t.enemies
    $col = if ($t.color -eq 'rainbow') { '~RB~' } else { $C[$t.color] }
    Spawn-Float 18 6 ("{0:N0}!" -f $burst) $col 20
    if ($script:bossActive) {
        $script:bossHp = [math]::Max(0.0, $script:bossHp - ($burst / 250000.0))
        $script:bossFlash = 6
        if ($script:bossHp -le 0) { $script:bossHp = 1.0 }   # phase refill
    }
}

function Update-Entities {
    param([bool]$fast)
    # enemies
    $mult = if ($fast) { 2.0 } else { 1.0 }
    $keep = New-Object System.Collections.ArrayList
    foreach ($e in $enemies) {
        if ($e.hit -gt 0) { $e.hit-- }
        $e.x += $e.vx * $mult
        if ($e.x -gt $roninX + 1) { [void]$keep.Add($e) }
    }
    $script:enemies = $keep
    # sparks
    $ks = New-Object System.Collections.ArrayList
    foreach ($s in $sparks) {
        $s.x += $s.vx; $s.y += $s.vy; $s.vy += 0.12; $s.life--
        if ($s.life -gt 0 -and $s.y -lt $playBot + 1) { [void]$ks.Add($s) }
    }
    $script:sparks = $ks
    # floats
    $kf = New-Object System.Collections.ArrayList
    foreach ($f in $floats) { $f.y -= 0.45; $f.life--; if ($f.life -gt 0) { [void]$kf.Add($f) } }
    $script:floats = $kf
    # embers (ambient)
    $ke = New-Object System.Collections.ArrayList
    foreach ($m in $embers) { $m.y -= 0.25; $m.x += $m.vx; $m.life--; if ($m.life -gt 0) { [void]$ke.Add($m) } }
    $script:embers = $ke
}

function Strike-Nearest {
    # kill the closest in-range enemy, throw sparks + sfx
    $best = $null; $bx = 999
    foreach ($e in $enemies) { if ($e.x -le $inRange -and $e.x -lt $bx) { $bx = $e.x; $best = $e } }
    if ($null -ne $best) {
        $col = if ($curTier.color -eq 'rainbow') { '~RB~' } else { $C[$curTier.color] }
        Spawn-Sparks ([int]$best.x) ([int]$best.y) 6 $col
        if ($rnd.Next(0,3) -eq 0) { Spawn-Float ([int]$best.x) ([int]$best.y) ($SFX[$rnd.Next($SFX.Count)]) $C.gold 8 }
        $script:enemies.Remove($best)
        $script:shake = [math]::Max($script:shake, [double]$curTier.shake)
    }
}

# ── Renderers ──────────────────────────────────────────────────────────────────
function Bar {
    param([double]$frac,[int]$w)
    $frac = [math]::Max(0.0,[math]::Min(1.0,$frac))
    $f = [int][math]::Round($frac * $w)
    return ('█' * $f) + ('░' * ($w - $f))
}

function Draw-Frame {
    Clear-Canvas
    $ox = 0; $oy = 0
    if ($shake -gt 0.1) { $ox = $rnd.Next(-[int][math]::Ceiling($shake), [int][math]::Ceiling($shake)+1); $oy = $rnd.Next(-1,2) }

    # title bar
    $title = ' BUSHIDO // TOKEN ARENA '
    $bar = '═' * $W
    PStr 0 0 $bar $C.dark
    PStr ([int](($W - $title.Length)/2)) 0 $title $C.gold

    # side rails
    for ($y = 1; $y -le 14; $y++) { P 0 $y ([char]0x2551) $C.dark; P ($W-1) $y ([char]0x2551) $C.dark }

    # ── boss (right side) ──
    if ($bossActive) {
        $bframe = if ($bossFlash -gt 0) { $Boss.roar } else { $Boss.loom }
        $bcol = if ($bossFlash -gt 0) { $C.blood } else { $C.violet }
        PSprite ($W - $BossW - 2 + $ox) (2 + $oy) $bframe $bcol
        PStr ($W - $BossW - 2) 9 ('HP ' + (Bar $bossHp 12)) $C.blood
    }

    # ── embers (ambient, idle) ──
    foreach ($m in $embers) { P ([int]$m.x + $ox) ([int]$m.y + $oy) '.' $C.ember }

    # ── enemies ──
    foreach ($e in $enemies) {
        $g = if ($e.hit -gt 0) { $EnemyHit[$rnd.Next($EnemyHit.Count)] } else { $e.g }
        $ec = if ($e.hit -gt 0) { $C.white } else { $C.ash }
        P ([int]$e.x + $ox) ([int]$e.y + $oy) $g $ec
    }

    # ── ronin ──
    $rcol = $C.bone
    $frameName = 'idleA'
    switch ($state) {
        'IDLE'     { $frameName = if ((($frame -shr 3) -band 1) -eq 0) { 'idleA' } else { 'idleB' } }
        'CHARGING' { $frameName = if ((($frame -shr 2) -band 1) -eq 0) { 'stance' } else { 'windup' }; $rcol = $C.ice }
        'CLIMAX'   {
            $seq = @('windup','slashA','slashB','recover')
            $frameName = $seq[ ([int]($frame) % 4) ]
            $rcol = if ($curTier.color -eq 'rainbow') { '~RB~' } else { $C[$curTier.color] }
        }
    }
    PSprite ($roninX + $ox) ($roninY + $oy) $Ronin[$frameName] $rcol

    # blade arc flourish during climax
    if ($state -eq 'CLIMAX' -and ($frameName -eq 'slashA' -or $frameName -eq 'slashB')) {
        $arcY = if ($frameName -eq 'slashA') { $roninY + 2 } else { $roninY + 5 }
        for ($k = 0; $k -lt 6; $k++) { P ($bladeX + $k + $ox) ($arcY + $oy) ([char]0x2550) $rcol }
    }

    # ── sparks ──
    foreach ($s in $sparks) {
        $sc = if ($s.c -eq '~RB~') { '~RB~' } else { $s.c }
        P ([int]$s.x + $ox) ([int]$s.y + $oy) $s.g $sc
    }

    # ── floats ──
    foreach ($f in $floats) { PStr ([int]$f.x + $ox) ([int]$f.y + $oy) $f.text $f.c }

    # ── callout banner ──
    if ($calloutFrames -gt 0 -and $calloutText) {
        $cx = [int](($W - $calloutText.Length) / 2)
        $cc = if ((($frame -shr 1) -band 1) -eq 0) { $C.white } else { $C.gold }
        PStr $cx 1 $calloutText $cc
    }

    # ── HUD ──
    $mid = '╠' + ('═' * ($W - 2)) + '╣'
    PStr 0 15 $mid $C.dark
    for ($y = 16; $y -le 20; $y++) { P 0 $y ([char]0x2551) $C.dark; P ($W-1) $y ([char]0x2551) $C.dark }
    # bottom border stops one cell short of the corner — writing the very
    # bottom-right cell can trigger terminal auto-scroll / jitter.
    $bot = '╚' + ('═' * ($W - 3)) + '╝'
    PStr 0 21 $bot $C.dark

    # status: plain text + a separate colour (never embed ANSI in PStr text)
    $statusTxt = 'IDLE - awaiting orders'; $stateCol = $C.ash
    switch ($state) {
        'CHARGING' { $statusTxt = 'CHARGING' + ('.' * ($frame % 4)); $stateCol = $C.ice }
        'CLIMAX'   { $statusTxt = '** ENGAGED **'; $stateCol = $C.ember }
    }
    PStr 2 16 'STATE' $C.dark
    PStr 9 16 $statusTxt $stateCol

    PStr 2 17 ("FOCUS  " + (Bar ([math]::Min(1.0, $comboCount/40.0)) 16)) $C.ice
    PStr 2 18 ("RAGE   " + (Bar $rage 16)) $C.blood

    $rankCol = if ($curTier.color -eq 'rainbow') { '~RB~' } else { $C.gold }
    PStr 30 16 ("COMBO  x$comboCount") $C.gold
    PStr 30 17 ("TURN   {0,8:N0} tok" -f [int]$Stats['lastTurnTokens']) $C.white
    PStr 30 18 ("TOTAL  {0,8:N0} tok" -f [int]$Stats['total']) $C.steel
    PStr 30 19 ("RANK   " + [string]$Stats['rank']) $rankCol

    PStr 2 19 ("IN {0,7:N0}  RD {1,7:N0}" -f [int]$Stats['inputNew'],[int]$Stats['cacheHit']) $C.dim
    PStr 2 20 ("WR {0,7:N0}  OUT {1,6:N0}" -f [int]$Stats['cacheWrite'],[int]$Stats['outputTok']) $C.dim
    PStr 30 20 ("cache hit {0}%   {1}" -f [int]$Stats['cacheRatio'],[string]$Stats['timestamp']) $C.dim
}

function Render {
    $sb = New-Object System.Text.StringBuilder
    [void]$sb.Append("$ESC[H")
    $cur = [char]0
    $curCol = '__init__'
    for ($y = 0; $y -lt $H; $y++) {
        for ($x = 0; $x -lt $W; $x++) {
            $i = $y * $W + $x
            $col = $colk[$i]
            if ($col -eq '~RB~') { $col = (RainbowFg ($frame + $x + $y)) }
            if ($col -ne $curCol) {
                if ($null -eq $col) { [void]$sb.Append($RST) } else { [void]$sb.Append($col) }
                $curCol = $col
            }
            [void]$sb.Append($cells[$i])
        }
        if ($y -lt $H - 1) { [void]$sb.Append("`n") }
    }
    [void]$sb.Append($RST)
    [Console]::Out.Write($sb.ToString())
}

# ── Boot ───────────────────────────────────────────────────────────────────────
$Host.UI.RawUI.WindowTitle = 'BUSHIDO // Token Arena'
try {
    $sz = $Host.UI.RawUI.BufferSize; $sz.Width = [math]::Max($sz.Width, $W); $sz.Height = [math]::Max($sz.Height, $H + 2); $Host.UI.RawUI.BufferSize = $sz
    $ws = $Host.UI.RawUI.WindowSize; $ws.Width = [math]::Max(64, $W); $ws.Height = [math]::Max(24, $H + 1); $Host.UI.RawUI.WindowSize = $ws
} catch {}
try { [Console]::CursorVisible = $false } catch {}
try { [Console]::Write("$ESC[2J") } catch {}

# Optional self-terminating frame cap (used by automated tests). 0 = run forever.
$maxFrames = 0
if ($env:ARENA_MAX_FRAMES) { [int]::TryParse($env:ARENA_MAX_FRAMES, [ref]$maxFrames) | Out-Null }

# Seed: adopt current burstId WITHOUT replaying it, so opening mid-session is calm.
# In frame-capped test mode, seed -1 so the existing burst replays as a climax.
Read-Stats
$seenBurst  = if ($maxFrames -gt 0) { -1 } else { [int]$Stats['burstId'] }
$comboCount = [int]$Stats['turnCount']

$sw = [System.Diagnostics.Stopwatch]::StartNew()
try {
    while ($true) {
        if ($maxFrames -gt 0 -and $frame -ge $maxFrames) { break }
        # input: q to quit (KeyAvailable throws if stdin is redirected)
        try {
            if ([Console]::KeyAvailable) {
                $key = [Console]::ReadKey($true)
                if ($key.KeyChar -eq 'q' -or $key.KeyChar -eq 'Q') { break }
            }
        } catch {}

        Read-Stats
        $comboCount = [int]$Stats['turnCount']

        # new burst -> climax
        if ([int]$Stats['burstId'] -gt $seenBurst) {
            $seenBurst = [int]$Stats['burstId']
            if ([int]$Stats['total'] -ge $BossThreshold) { $bossActive = $true }
            Trigger-Climax ([int]$Stats['lastTurnTokens']) ([int]$Stats['total'])
        }

        # state from status (unless mid-climax)
        if ($state -ne 'CLIMAX') {
            if ($Stats['status'] -eq 'thinking') {
                if ($state -ne 'CHARGING') { $state = 'CHARGING' }
                if ($enemies.Count -lt 4 -and ($frame % 10) -eq 0) { Spawn-Enemies 1 }
            } else {
                $state = 'IDLE'
            }
        }

        # ambient embers in idle
        if ($state -eq 'IDLE' -and ($frame % 6) -eq 0) {
            [void]$embers.Add(@{ x=[double]$rnd.Next(2,$W-2); y=[double]$playBot; vx=($rnd.NextDouble()*0.4-0.2); life=$rnd.Next(8,18) })
        }

        $fast = ($state -eq 'CLIMAX')
        Update-Entities $fast

        if ($state -eq 'CLIMAX') {
            if (($frame % 2) -eq 0) { Strike-Nearest }
            $climaxFrames--
            if ($climaxFrames -le 0) {
                $state = if ($Stats['status'] -eq 'thinking') { 'CHARGING' } else { 'IDLE' }
            }
        }

        # ease rage + decay shake/callout
        $rage += ($rageTarget - $rage) * 0.25
        if ($state -ne 'CLIMAX') { $rageTarget = [math]::Max(0.0, $rageTarget - 0.01) }
        if ($shake -gt 0) { $shake = [math]::Max(0.0, $shake - 0.6) }
        if ($calloutFrames -gt 0) { $calloutFrames-- }
        if ($bossFlash -gt 0) { $bossFlash-- }

        Draw-Frame
        Render
        $frame++

        # adaptive pacing
        $target = if ($state -eq 'IDLE') { 100 } else { 55 }
        $el = $sw.ElapsedMilliseconds
        $sleep = $target - ($el % $target)
        Start-Sleep -Milliseconds ([math]::Max(8, $sleep))
    }
}
finally {
    try { [Console]::CursorVisible = $true } catch {}
    try { [Console]::Write($RST + "$ESC[2J$ESC[H") } catch {}
    Write-Host 'Arena closed. Token monitor stopped.'
}
