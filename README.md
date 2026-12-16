# Ichor for Claude Code

[![dependencies](https://img.shields.io/badge/dependencies-bash%205%20%C2%B7%20jq%20%C2%B7%20git-blue)](#install)
[![Claude Code](https://img.shields.io/badge/Claude%20Code-2.1.348-blueviolet)](https://code.claude.com)
[![license](https://img.shields.io/badge/license-MIT-grey)](LICENSE)

A dark red colour theme, a two-line status line and a set of spinner verbs for the [Claude Code](https://code.claude.com) CLI. It is the Claude Code part of Ichor, the near-black and blood-red desktop I run on Fedora KDE.

![Claude Code with the Ichor theme, status line under the prompt](previews/session.png)

## What's in it

| Part | File | Installed to |
|---|---|---|
| Colour theme | `themes/ichor.json` | `~/.claude/themes/ichor.json` (picked as `custom:ichor`) |
| Status line | `statusline.sh` (bash 5, jq, git, no network) | `~/.claude/ichor/statusline.sh`, run once a second |
| Spinner verbs and tips | `settings.ichor.json` | `spinnerVerbs` and `spinnerTipsOverride` in `settings.json` |

The status line has two lines. The top one shows where you are: project, branch, commits ahead and behind, changed files, pull request, worktree, lines added and removed, then the model and effort level. The bottom one shows how much room is left: context, the 5-hour and 7-day limits with their reset times, and the prompt cache. Bars fill in a dark red, and a brighter red glint moves one cell along them each second. A percentage turns bright red at 90%.

![The status line](previews/statusline.png)

## Install

```sh
git clone https://github.com/GonzMenSeb/claude-code-ichor
cd claude-code-ichor
./install.sh
```

It copies the theme and the status line into your Claude Code folder (`CLAUDE_CONFIG_DIR` or `~/.claude`) and sets four keys in `settings.json`: `theme`, `statusLine`, `spinnerVerbs` and `spinnerTipsOverride`. Other keys are left alone, and `settings.json` is backed up first.

| Option | Does |
|---|---|
| `--no-pulse` | No glint; the status line refreshes every 30 s |
| `--no-spinner` | Keep Claude Code's own verbs and tips |
| `--theme-only` | Only the colour theme |
| `--dry-run` | Show what would change |
| `--uninstall` | Remove the files and the four keys |

You need `jq`, bash 5 and git (on macOS, `brew install bash`), and a [Nerd Font](https://www.nerdfonts.com) in your terminal for the folder, branch and tree icons.

For the theme alone, without cloning:

```sh
claude plugin marketplace add GonzMenSeb/claude-code-ichor
claude plugin install ichor@gonzmenseb-ichor
```

Then pick Ichor in `/theme`. Plugins can't set a status line or spinner verbs, so use `install.sh` for those.

## Making it yours

Everything worth changing is in three files.

**`statusline.sh`, colours.** The palette is a block of `R;G;B` constants near the top (`BONE`, `FOG`, `MUTE`, `SEAM`, `ART`, `LICHEN`, `DUSK`, `PLUM`, `EMBER`, `COPPER`). The comment under it says what each hue is used for. The bar colours sit just below: `FILL` for the filled part, `TRAIL` and `LEAD` either side of the glint, `ALARM` for a percentage at 90% or more. The model name uses `DUSK_HI`, and the effort colours are in `seg_model()`: low lichen, medium fog, high ember, xhigh copper, max arterial red.

**`statusline.sh`, thresholds and layout.**
- The 90% alarm is in `lvl()`.
- The cache dot turns copper in the cache's last stretch: 5 minutes of a 1-hour cache, 1 minute of a 5-minute one (`cool=`).
- The layouts step down by terminal width near the end of the file: the limit bars drop below 100 columns, the context bar and diff below 70.
- Bar lengths are the numbers passed to `seg_ctx` and `seg_rl` there (12 cells for context, 6 for each limit).

**`themes/ichor.json`.** One hex colour per Claude Code theme token, on top of the `dark` base. `claude` and `claudeShimmer` are the spinner, `diffAdded`/`diffRemoved` the diffs, `planMode`, `autoAccept`, `warning` and `error` the permission mode lines. `clawd_body` and `clawd_background` colour the mascot; the docs don't list them yet.

**`settings.ichor.json`.** The spinner verbs and the five tips. Edit them, then run `./install.sh` again.

The status line also reads a few environment variables. Put them in front of the command in `settings.json`, for example `"command": "ICHOR_SL_COST=1 ~/.claude/ichor/statusline.sh"`.

| Variable | Default | Does |
|---|---|---|
| `ICHOR_SL_PULSE` | `1` | `0` turns the glint off (then set `refreshInterval` to 30) |
| `ICHOR_SL_MAXW` | `120` | Widest the lines may get |
| `ICHOR_SL_PADDING` | `0` | Match it to `statusLine.padding` |
| `ICHOR_SL_COST` | off | `1` shows the session's estimated cost |
| `ICHOR_SL_STYLE` | `ledger` | `line` (one row) or `stack` (three rows) |

## How it works

- **Data.** Everything comes from the JSON Claude Code pipes to the script on each run, plus `git status --porcelain=v2`, cached for 5 seconds and run without locks.
- **The glint.** Claude Code reruns the script at most once a second and shows its output until the next run. The script picks its frame from the clock and moves the glint one cell per run. Bars with only 1 or 2 filled cells pulse their tip instead.
- **Cost.** One `jq` call per run, about 15 to 20 ms, roughly 2% of one core at one run a second.
- **Spinner shimmer.** The shimmer on the spinner verb is Claude Code's own. It stops about 10 seconds into thinking, and after about 17 seconds Claude Code draws the verb in the `warning` colour. A theme can't change that.
- **Reduced motion.** The script can't see Claude Code's `prefersReducedMotion`, so set `ICHOR_SL_PULSE=0` if you use it.

[docs/RESEARCH.md](docs/RESEARCH.md) lists what was checked against the Claude Code docs and source, and what is still unconfirmed.

## Repo layout and tests

```
install.sh            installer (--help)
statusline.sh         the status line
themes/ichor.json     the colour theme
settings.ichor.json   spinner verbs and tips
.claude-plugin/       plugin and marketplace manifests
test/run.sh           fixtures, 29 states and a width check
tools/previews.py     redraws previews/ from test/out (needs Pillow)
tools/ansi2png.py     terminal output to PNG
tools/ansi2html.py    terminal output to HTML
docs/RESEARCH.md      notes on Claude Code's theming
```

`test/run.sh` builds throwaway git repos and fake sessions in `/tmp`, renders every state into `test/out/`, and fails if any line is wider than the terminal at 23 widths from 36 to 220 columns. To try one state by hand: `COLUMNS=124 ./statusline.sh < test/out/mid.json`.

The status lines in `previews/` are the script's real output. The rest of the Claude Code screen in those pictures is a mock in the theme's colours.

## Related

[herdr-ichor](https://github.com/GonzMenSeb/herdr-ichor) is the same look for the Herdr agent multiplexer.

## Licence

MIT, © 2026 Sebastián Mendoza González. See [LICENSE](LICENSE). Claude Code is made by Anthropic; this is a community theme, not made or reviewed by them.
