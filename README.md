<div align="center">

# Ichor for Claude Code

**The Ichor look for the [Claude Code](https://code.claude.com) CLI: a near-black screen where red means something is live or close to a limit,<br>a colour theme, a two-line status line with a heartbeat on its bars, and spinner verbs to match.**

[![Claude Code theme](https://img.shields.io/badge/claude%20code-theme-0b0a0c?labelColor=121014&color=d42a35)](#install)
[![Status line](https://img.shields.io/badge/status%20line-bash%20%2B%20jq-0b0a0c?labelColor=121014&color=5c5459)](#the-status-line)
[![License](https://img.shields.io/badge/license-MIT-0b0a0c?labelColor=121014&color=5c5459)](#credits-and-licence)

![Claude Code with the Ichor theme in bypass permissions mode, the status line under the prompt](previews/session.png)

</div>

Ichor is the blood-red void desktop I use on Fedora KDE. This repo is its Claude Code part. Text, tool calls and borders stay grey. The spinner is the one red thing that moves, the permission mode line takes the mode's own colour, and the status line under the prompt answers two questions: where am I, and how much room is left.

<table>
<tr>
<td width="33%" valign="top"><b>A theme for every token</b><br>Base <code>dark</code>, with all the colour tokens Claude Code documents overridden: accents, diffs, mode lines, usage meter, subagent colours and the ultrathink rainbow.</td>
<td width="33%" valign="top"><b>A status line you read in one look</b><br>Place on top (project, branch, git state, lines changed), budget below (context, 5-hour and 7-day limits, prompt cache). Hues name things; one red measures.</td>
<td width="33%" valign="top"><b>It beats</b><br>A glint runs along the red bars one cell a second, like the shimmer that crosses the spinner verb. The number beside a bar turns alarm red at 90%.</td>
</tr>
</table>

---

## What it changes

| Piece | What you get | Where it goes |
|---|---|---|
| Colour theme | [`themes/ichor.json`](themes/ichor.json) | `~/.claude/themes/ichor.json`, picked as `custom:ichor` |
| Status line | [`statusline.sh`](statusline.sh): two lines, bash 5 + jq + git, no network | `~/.claude/ichor/statusline.sh`, run every second |
| Spinner verbs | Clotting, Coagulating, Transfusing, Cauterizing, Hemorrhaging tokens and ten more | `spinnerVerbs` in `settings.json` |
| Spinner tips | Five tips under the label "Ichor tip", about what the status line colours mean | `spinnerTipsOverride` in `settings.json` |

These are the parts of Claude Code's look that a user can set today (checked against the docs on December 15, 2026, see [docs/RESEARCH.md](docs/RESEARCH.md)). Claude Code draws the rest itself: the layout, the glyphs, the spinner animation and the mode line wording don't change. Your terminal's own 16 colours and font are set in the terminal, not here.

## Install

```sh
git clone https://github.com/GonzMenSeb/claude-code-ichor
cd claude-code-ichor
./install.sh
```

The script copies the theme and the status line into your Claude Code folder (`CLAUDE_CONFIG_DIR`, or `~/.claude`) and adds four keys to `settings.json`: `theme`, `statusLine`, `spinnerVerbs` and `spinnerTipsOverride`. Every other key stays as it was. It backs up `settings.json` first, next to itself, and writes through a symlink if your `settings.json` lives in a dotfiles repo.

| Option | Does |
|---|---|
| `--no-pulse` | No heartbeat on the bars; the status line refreshes every 30 seconds instead of every second |
| `--no-spinner` | Keep Claude Code's own spinner verbs and tips |
| `--theme-only` | Only the colour theme |
| `--dry-run` | Print what would change and change nothing |
| `--uninstall` | Remove the files and the Ichor keys (your old status line command is in the backup) |

Needs `jq` everywhere, plus bash 5 and git for the status line. On macOS the system bash is 3.2, so install a newer one with `brew install bash`. The status line icons need a [Nerd Font](https://www.nerdfonts.com) in the terminal; Ichor uses MonaspiceNe Nerd Font.

If `~/.claude/themes/` didn't exist when Claude Code started, restart it once. After that Claude Code reloads the theme file whenever it changes.

**Theme only, as a plugin.** The repo is also a plugin marketplace, so you can get just the colour theme without cloning:

```sh
claude plugin marketplace add GonzMenSeb/claude-code-ichor
claude plugin install ichor@gonzmenseb-ichor
```

Then pick Ichor in `/theme`. A plugin can't set a status line or spinner verbs, so for those use `install.sh`.

## The status line

![The status line mid session](previews/statusline.png)

**Line one, place.** The project folder in plum (the main checkout's name, also from inside a worktree), the branch in dusk, commits ahead in lichen and behind in ember, changed files in fog, the open pull request number, the worktree name, and the lines added and removed this session. On the right: the model in dusk `#929fc6`, then its effort level on a heat ramp: low lichen, medium fog, high ember, xhigh copper, max arterial.

**Line two, budget.** The context window (bar, percentage of the auto-compact window, then tokens in context over the model's window), the 5-hour and 7-day limits with the time until each resets. On the right: the prompt cache, with a lichen dot while warm, copper in its last 5 minutes, hollow when cold, then the hit ratio and the time until it goes cold.

### The heartbeat

<p align="center"><img src="previews/heartbeat.gif" alt="Twelve real frames, one per second: an arterial glint moves one cell along the red bars each second"></p>

The bars fill in oxblood `#6e0f17`, a deep red that reads as red on near-black without glowing, so three bars on one line stay calm. A status line can't animate by itself: Claude Code runs the script and shows what it printed until the next run, at most once a second. So the script draws one frame per run and picks the frame from the clock, and every frame moves a glint one cell along the fill, from the start of the bar to the tip of the fill, then starts again. The glint is one arterial `#d42a35` cell with blood `#a31219` behind it and a dimmer red ahead (both with a little less blue than the palette's blood, so they stay red in tmux's 256 colours), so each step reads as motion; it never goes lighter than arterial, so it doesn't flash on near-black. On a bar with only 1 or 2 filled cells a glint could only blink, so there the tip cell pulses instead, one step a second: oxblood, blood, arterial, blood. These are the script's real frames with the context at 96%: one pass of the 12-cell context bar, three pulses of the 2-cell 5h bar's tip and three passes of the 4-cell 7d bar. The context percentage is alarm red `#ff4545` because it is past 90%.

The script takes about 15 to 20 ms a run (one `jq` call, git cached for 5 seconds, the glint is plain bash arithmetic), so a run every second costs about 2% of one core. `./install.sh --no-pulse` turns it off.

### What it shows in each state

![Ten states of the status line](previews/states.png)

Things leave when they stop mattering: no upstream, no arrows; nothing changed, no diff; no worktree, no tree; on an API key there are no 5h and 7d limits; before the first reply there is no cache. Claude Code passes the terminal width in `COLUMNS`, and the script steps down through narrower layouts (limit bars go under 100 columns, the context bar and diff under 70) so Claude Code never has to cut a line.

### Where the numbers come from

Everything comes from the JSON Claude Code sends the script on every run, except the git state (`git status --porcelain=v2 --branch`, cached 5 seconds per session and run without optional locks, so it never blocks Claude's own git) and the reset countdowns (`resets_at` minus now). The prompt cache fields (`prompt_cache.*`) are in Claude Code 2.1.251 and later; on older versions the script works them out from the session transcript.

### Options

Set them in front of the command in `settings.json`, for example `"command": "ICHOR_SL_COST=1 ~/.claude/ichor/statusline.sh"`.

| Variable | Default | Does |
|---|---|---|
| `ICHOR_SL_PULSE` | `1` | `0` turns the heartbeat off (then set `refreshInterval` to 30) |
| `ICHOR_SL_MAXW` | `120` | Widest the two lines may get |
| `ICHOR_SL_PADDING` | `0` | Set it to the same value as `statusLine.padding` |
| `ICHOR_SL_COST` | off | `1` shows the session's estimated cost before the model. Off because on a subscription it is a list-price estimate and the limits are the real budget |
| `ICHOR_SL_STYLE` | `ledger` | `line` or `stack`: the two layouts that were tried and not chosen |

The script doesn't see Claude Code's `prefersReducedMotion` setting, so if you turn that on, set `ICHOR_SL_PULSE=0` too.

## The theme

![The main theme colours](previews/palette.png)

Greys carry the structure: bone `#d9cfcf` text, fog `#8f8589` hints, seam `#2e292f` borders, ash `#1a171b` behind your own messages. The brand accent is arterial `#d42a35` with a bone shimmer crossing the spinner verb. Claude Code only runs that shimmer in the first 10 seconds or so of thinking; once it says "still thinking", the sweep stops, and after about 17 seconds it draws the verb in `warning` copper without a shimmer (the same in 2.1.347 and 2.1.348). Added lines sit on a dim lichen background and removed lines on a dim oxblood one, with brighter word highlights. The mascot in the welcome header is arterial on void, through `clawd_body` and `clawd_background`, two tokens the docs leave out (checked in Claude Code 2.1.347); while ultracode is on, Claude Code draws it in `effortUltra` with its wand in `warning` instead.

Each permission mode gets its own colour on the line under the prompt:

![The six permission mode lines](previews/modes.png)

Plan mode is teal, accept edits plum, auto mode copper (the `warning` token), and bypass permissions and don't ask are drawn with `error`, the terminal red, because those are the modes that never stop to ask. The "(shift+tab to cycle)" hint is the same colour, dimmed. Which token colours which mode comes from the docs and from reading Claude Code's own code; see [docs/RESEARCH.md](docs/RESEARCH.md).

## About the pictures

The status lines in every picture are the script's exact output for the test fixtures, drawn by [`tools/previews.py`](tools/previews.py). The rest of the Claude Code screen in `session.png` and `modes.png` is a mock in the theme's colours: the wording and spacing follow Claude Code 2.1.3xx, but Claude Code draws that part itself and it changes between versions. The pictures use DejaVu Sans Mono with the three Nerd Font icons drawn as shapes, so in your terminal the icons and the font will look like your Nerd Font.

## Testing

```sh
test/run.sh             # builds fixture git repos and fake sessions in /tmp, runs every state into test/out/
test/run.sh --show      # also prints each state
python3 tools/previews.py   # redraws previews/ from test/out (needs Pillow)
```

`test/run.sh` covers 29 states (fresh session, mid session, context at 79% and 93%, limit close, cache cooling and cold, worktrees, sub-folder, pull request, narrow terminals, no rate limits, the transcript fallback, twelve heartbeat frames) and then runs a width check: every state at 23 widths from 36 to 220 columns, with the pulse off and on, fails if any line is wider than `COLUMNS - 4`.

To try one by hand: `COLUMNS=124 ./statusline.sh < test/out/mid.json` (after a test run).

## What's in the repo

```
install.sh                  installer, --help for options
statusline.sh               the status line
themes/ichor.json           the colour theme (also the plugin's theme)
settings.ichor.json         the settings install.sh merges
.claude-plugin/             plugin and marketplace manifests, plugin icon
test/run.sh                 fixtures and checks
tools/ansi2png.py           draws terminal output into PNGs
tools/ansi2html.py          the same into HTML, for design pages
tools/previews.py           builds previews/
docs/RESEARCH.md            what was checked in the Claude Code docs, and what is still unconfirmed
```

## Related

- [herdr-ichor](https://github.com/GonzMenSeb/herdr-ichor): the same look for the Herdr agent multiplexer, where Claude Code usually runs.

## Credits and licence

- **Claude Code** is made by Anthropic. The theme format, the status line JSON and the setting names come from the [Claude Code docs](https://code.claude.com/docs). The spinner shimmer this status line imitates is Claude Code's own `claudeShimmer`.
- **Nerd Fonts** ([nerdfonts.com](https://www.nerdfonts.com)) supply the folder, branch and tree glyphs the status line prints. No font is bundled.
- The preview pictures are set in **DejaVu Sans Mono** (Bitstream Vera licence); the font is not bundled.
- Everything in this repo is **MIT**, © 2026 Sebastián Mendoza González. See [LICENSE](LICENSE).

<div align="center"><sub>Ichor is a community theme. It is not made or reviewed by Anthropic.</sub></div>
