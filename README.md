# BUSHIDO // TOKEN ARENA

A skull samurai fights in your terminal while you use Claude Code — and his intensity is powered by how many tokens you burn each turn.

Every time Claude Code finishes a response, it tallies your token usage and triggers a combo strike in a separate terminal window. The more tokens the turn used, the more enemies spawn, the harder the screen shakes, and the wilder the colors flash. Hit 150,000 session tokens and a skull boss appears.

```
 ══════════════════════════════════════════════════════════════
              BUSHIDO // TOKEN ARENA
   TOKEN SLAYER!          ** ENGAGED **
 ║                                                            ║
 ║   ____              x   +   %   #                   .-====║
 ║  /,--.\             *    #      x      .-=======-.  / _   ║
 ║  |o  o|=>══════════           *SHNK*  /  O     O  \|      ║
 ║  \ -- /          62,190!             |   ._____.   |       ║
 ║  /|##|\                              \  |_|_|_|  /        ║
 ║   J  L      . '  .  *    +           '-._____.-'          ║
 ╠════════════════════════════════════════════════════════════╣
 ║ STATE  ** ENGAGED **           COMBO  x9                   ║
 ║ FOCUS  ████████████░░░░        TURN    62,190 tok          ║
 ║ RAGE   █████████████████       TOTAL  184,300 tok          ║
 ║ IN   2,100  RD  140,200        RANK   CONTEXT HOG          ║
 ╚════════════════════════════════════════════════════════════╝
```

## What you need

- **Windows 10 or 11** — the game engine is PowerShell 5.1 (built into Windows)
- **Windows Terminal** — needed for full color and Unicode rendering. Free from the [Microsoft Store](https://aka.ms/terminal) or already installed on Windows 11
- **Claude Code** — the Anthropic CLI. Install it with `npm install -g @anthropic-ai/claude-code` if you haven't already

That's it. No Python, no Node dependencies, nothing to compile.

## Install

### Automatic (recommended)

1. Clone this repo anywhere on your machine:
   ```
   git clone https://github.com/kunacosta/SAMURAI-Display-CLAUDE-token-usage.git
   cd SAMURAI-Display-CLAUDE-token-usage
   ```

2. Run the installer (right-click PowerShell → "Run as administrator" is NOT needed):
   ```
   powershell -ExecutionPolicy Bypass -File install.ps1
   ```

3. Restart Claude Code.

On your next Claude Code session, a new terminal window will open automatically with the arena. Submit any prompt to see the ronin react.

### Manual install

If you prefer to install without running a script:

1. Copy everything inside the `hooks/` folder to `C:\Users\<YourName>\.claude\hooks\`
   (create the `hooks` folder if it doesn't exist)

2. Open `C:\Users\<YourName>\.claude\settings.json` in a text editor.
   If the file doesn't exist, create it with `{}` as the content first.

3. Add the following inside the `"hooks"` key (create the key if it isn't there):
   ```json
   "hooks": {
     "SessionStart": [
       {
         "matcher": "",
         "hooks": [
           {
             "type": "command",
             "command": "powershell -NoProfile -NonInteractive -File C:\\Users\\<YourName>\\.claude\\hooks\\launch_watch.ps1",
             "async": true,
             "timeout": 10
           }
         ]
       }
     ],
     "UserPromptSubmit": [
       {
         "matcher": "",
         "hooks": [
           {
             "type": "command",
             "command": "powershell -NoProfile -NonInteractive -File C:\\Users\\<YourName>\\.claude\\hooks\\token_thinking.ps1",
             "timeout": 5
           }
         ]
       }
     ],
     "Stop": [
       {
         "matcher": "",
         "hooks": [
           {
             "type": "command",
             "command": "powershell -NoProfile -NonInteractive -File C:\\Users\\<YourName>\\.claude\\hooks\\token_display.ps1",
             "timeout": 10
           }
         ]
       }
     ]
   }
   ```
   Replace `<YourName>` with your Windows username everywhere.

4. Restart Claude Code.

> **Important:** The `.ps1` files must be saved with **UTF-8 with BOM** encoding for PowerShell 5.1 to render the box-drawing characters correctly. The automatic installer handles this. If you copy the files manually, run this PowerShell snippet once after copying to fix the encoding:
> ```powershell
> $hooksDir = "$env:USERPROFILE\.claude\hooks"
> $bom = [System.Text.UTF8Encoding]::new($true)
> foreach ($f in Get-ChildItem $hooksDir -Filter *.ps1) {
>     $content = [System.IO.File]::ReadAllText($f.FullName, [System.Text.Encoding]::UTF8)
>     [System.IO.File]::WriteAllText($f.FullName, $content, $bom)
> }
> ```

## Test it without spending tokens

Open two terminal windows in your `~/.claude/hooks/` folder, then run:

**Window 1 — the arena:**
```
powershell -NoProfile -File token_live_watch.ps1
```

**Window 2 — the test driver:**
```
powershell -NoProfile -File arena_test.ps1 -Loop
```

The driver sends fake bursts through all seven intensity tiers, including the boss tier. Press `q` in the arena window to close it.

## Intensity tiers

Each Claude Code turn fires a combo scaled to that turn's token burst:

| Tokens (per turn) | Tier          | Callout                  | Color   |
|-------------------|---------------|--------------------------|---------|
| 0 – 4,999         | WARM-UP       | first blood.             | White   |
| 5,000 – 14,999    | SOLID HIT     | NICE.                    | Steel   |
| 15,000 – 34,999   | BIG BRAIN     | TOKEN SLAYER!            | Ice     |
| 35,000 – 79,999   | CONTEXT HOG   | COMBO BREAKER!!          | Poison  |
| 80,000 – 159,999  | SPICY UNIT    | CONTEXT OVERKILL!!       | Ember   |
| 160,000 – 399,999 | INFERNO       | M E R C I L E S S       | Red     |
| 400,000+          | ABSOLUTE MAD  | THE 1M WINDOW. USED.     | Rainbow |

The skull boss appears once your **session total** reaches 150,000 tokens. Its HP bar drains with each turn; it refills when defeated, ready for the next phase.

## Token receipt

After every Claude Code response, a compact receipt is also printed inline in the same terminal where you type:

```
╭──────────────────────────────────────────────────────╮
│   CLAUDE CODE - TOKEN RECEIPT                        │
│   14:22:05  Mon 09-Jun-2026    Turns: 4              │
├──────────────────────────────────────────────────────┤
│   INPUT (new)   [████████░░░░░░░░░░░░░░]  2,418      │
│   CACHE READ    [████████████████████░░]  71,200     │
│   CACHE WRITE   [████░░░░░░░░░░░░░░░░░░]  8,100      │
│   OUTPUT        [████░░░░░░░░░░░░░░░░░░]  1,904      │
├──────────────────────────────────────────────────────┤
│   TOTAL        83,622 tokens        Cache hit: 89%   │
│   RANK  -  SPICY UNIT   | Claude needs a break.      │
╰──────────────────────────────────────────────────────╯
```

## How it works

Three Claude Code hooks wire this together:

- **SessionStart** — opens the arena window in Windows Terminal (or a plain console as fallback)
- **UserPromptSubmit** — fires when you hit Enter; signals "thinking" so the ronin charges up
- **Stop** — fires after Claude's response; tallies that turn's tokens, writes a state file the arena window polls, and triggers the combo

The arena reads a small JSON file (`token_stats.json`) that the hooks write — no network calls, no shared process, no latency added to Claude Code.

## Uninstall

Remove the three hook entries added to `~/.claude/settings.json` (the `SessionStart`, `UserPromptSubmit`, and `Stop` blocks), then delete the files from `~/.claude/hooks/`. The token receipt and arena window will stop appearing on the next session.

## Notes

- The arena enforces a single-instance guard (named mutex `Global\BushidoTokenArena`) so opening Claude Code in multiple tabs only spawns one arena window
- Press `q` in the arena window at any time to close it — it reopens next session
- In conhost (the old Windows console host), the arena will still render but without truecolor — switch to Windows Terminal for the full effect
