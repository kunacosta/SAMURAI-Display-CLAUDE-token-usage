# ════════════════════════════════════════════════════════════════════════════
#  BUSHIDO // TOKEN ARENA  —  assets
#  Dot-sourced by token_live_watch.ps1. Holds sprites, enemy/boss art, the
#  tier table (per-turn burst -> intensity), colour helpers, and SFX text.
#
#  NOTE: sprite/boss rows use single-cell ASCII only. Wide/emoji glyphs would
#  occupy two terminal cells while counting as one string char, which shifts
#  the canvas grid. Personality comes from colour, motion, particles + naming.
# ════════════════════════════════════════════════════════════════════════════

$ESC = [char]27

# ── Truecolor helpers (Windows Terminal). Plain text degrades fine in conhost. ─
function Fg { param([int]$r,[int]$g,[int]$b) "$ESC[38;2;$r;$g;${b}m" }
function Bg { param([int]$r,[int]$g,[int]$b) "$ESC[48;2;$r;$g;${b}m" }
$RST = "$ESC[0m"
$BLD = "$ESC[1m"
$DIM = "$ESC[2m"

# Named palette
$C = @{
    bone   = (Fg 235 232 220)
    steel  = (Fg 150 170 195)
    blood  = (Fg 220 40 40)
    ember  = (Fg 255 140 30)
    gold   = (Fg 255 205 60)
    poison = (Fg 120 220 90)
    ice    = (Fg 90 200 255)
    violet = (Fg 180 120 255)
    ash    = (Fg 110 110 120)
    dark   = (Fg 70 70 80)
    white  = (Fg 255 255 255)
}

# Rainbow cycle used at the top tier (returns an ESC fg for a given phase).
function RainbowFg {
    param([int]$phase)
    $t = ($phase % 60) / 60.0
    $r = [int][math]::Round(([math]::Sin(6.283 * $t + 0.000) * 0.5 + 0.5) * 255)
    $g = [int][math]::Round(([math]::Sin(6.283 * $t + 2.094) * 0.5 + 0.5) * 255)
    $b = [int][math]::Round(([math]::Sin(6.283 * $t + 4.188) * 0.5 + 0.5) * 255)
    Fg $r $g $b
}

# ── Ronin sprite frames ───────────────────────────────────────────────────────
# 6 rows each. The katana sweeps to the RIGHT (toward the horde). Engine pads
# every row to $RoninW, so exact literal widths are not required.
$Ronin = [ordered]@{
    idleA = @(
        '   ____   ',
        '  /,--.\  ',
        '  |o  o|  ',
        '  \ -- /  ',
        '  /|##|\  ',
        '   J  L   '
    )
    idleB = @(
        '          ',
        '   ____   ',
        '  /,--.\  ',
        '  |o  o|  ',
        '  \ -- /  ',
        '  /|##|\  '
    )
    stance = @(
        '   ____   ',
        '  /,--.\  ',
        '  |o  o|  ',
        '  \ -- /_ ',
        '  /|##|  \',
        '   J  L   '
    )
    windup = @(
        '   ____  /',
        '  /,--.\/ ',
        '  |o  o|  ',
        '  \ -- /  ',
        '  /|##|\  ',
        '   J  L   '
    )
    slashA = @(
        '   ____   ',
        '  /,--.\  ',
        '  |o  o|=>',
        '  \ -- /  ',
        '  /|##|\  ',
        '   J  L   '
    )
    slashB = @(
        '   ____   ',
        '  /,--.\  ',
        '  |o  o|  ',
        '  \ -- /  ',
        '  /|##|\_ ',
        '   J  L \>'
    )
    recover = @(
        '   ____   ',
        '  /,--.\  ',
        '  |o  o|  ',
        '  \ -- /  ',
        '  /|##|\  ',
        '   J  L   '
    )
}
$RoninW = 10
$RoninH = 6

# Blade-tip cell (relative to sprite origin) where the engine emits contact FX.
$BladeTip = @{
    slashA = @{ x = 9; y = 2 }
    slashB = @{ x = 9; y = 5 }
    windup = @{ x = 9; y = 0 }
}

# ── Enemy + particle glyphs (single-cell, terminal-safe) ──────────────────────
$EnemyGlyphs = @('+','x','*','%','#','o','=','v')   # advancing foes
$EnemyHit    = @('X','#','@','*')                    # 1 frame on being struck
$SparkGlyphs = @('.',"'",'*','o','+',':','`','"')    # burst debris

# ── Boss: THE OVERMIND (giant skull). loom + roar frames, ASCII only. ─────────
$Boss = [ordered]@{
    loom = @(
        '   .-=======-.   ',
        '  / _       _ \  ',
        ' |  O       O  | ',
        ' |   ._____.   | ',
        '  \  |_|_|_|  /  ',
        "   '-._____.-'   ",
        '      \|||/      '
    )
    roar = @(
        '   .-=======-.   ',
        '  /__       __\  ',
        ' | (O)     (O) | ',
        ' |   \.---./   | ',
        '  \  |VVVVV|  /  ',
        "   '-.|||||.-'   ",
        '     //|||\\     '
    )
}
$BossW = 17
$BossH = 7

# ── SFX text popups ───────────────────────────────────────────────────────────
$SFX = @('*KSSH*','*SHNK*','*THWIP*','*SLCE*','*KRAK*','*ZWING*','*SHRIP*')

# ── Tier table: per-turn BURST (lastTurnTokens) -> intensity ──────────────────
#   min     inclusive lower bound of this turn's token burst
#   name    rank banner
#   callout combo punchline shown on the climax
#   color   palette key for the flash/enemies this round ('rainbow' = cycle)
#   enemies foes spawned (capped by canvas)
#   shake   screen-shake magnitude (cells)
#   flurry  slash frames in the combo
#   rage    0..1 rage-bar fill
$BurstTiers = @(
    @{ min=0;      name='WARM-UP';      callout='first blood.';         color='ash';     enemies=3;  shake=0; flurry=2; rage=0.10 },
    @{ min=5000;   name='SOLID HIT';    callout='NICE.';                color='steel';   enemies=6;  shake=1; flurry=3; rage=0.28 },
    @{ min=15000;  name='BIG BRAIN';    callout='TOKEN SLAYER!';        color='ice';     enemies=10; shake=1; flurry=4; rage=0.45 },
    @{ min=35000;  name='CONTEXT HOG';  callout='COMBO BREAKER!!';      color='poison';  enemies=16; shake=2; flurry=5; rage=0.62 },
    @{ min=80000;  name='SPICY UNIT';   callout='CONTEXT OVERKILL!!';   color='ember';   enemies=22; shake=3; flurry=6; rage=0.80 },
    @{ min=160000; name='INFERNO';      callout='M E R C I L E S S';    color='blood';   enemies=30; shake=4; flurry=7; rage=0.92 },
    @{ min=400000; name='ABSOLUTE MAD'; callout='THE 1M WINDOW. USED.'; color='rainbow'; enemies=40; shake=6; flurry=9; rage=1.00 }
)

function Get-BurstTier {
    param([int]$burst)
    $sel = $BurstTiers[0]
    foreach ($t in $BurstTiers) { if ($burst -ge $t.min) { $sel = $t } }
    return $sel
}

# Boss emerges once the SESSION total crosses this line.
$BossThreshold = 150000
