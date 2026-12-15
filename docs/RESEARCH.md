# Research notes for the Ichor theme and status line (December 15, 2026)

Pages read in full or in the relevant sections. All fetched as markdown from code.claude.com.

## Status line: https://code.claude.com/docs/en/statusline.md

- Config: `statusLine: {type: "command", command, padding, refreshInterval (min 1 s), hideVimModeIndicator}`.
- Re-checked Dec 15, 2026 on code.claude.com/docs/en/statusline.md: "The minimum is `1`" (seconds) for `refreshInterval`;
  updates are debounced at 300 ms and a new update cancels a script that is still running. The heartbeat
  on the bars is built on that: one frame per run, chosen from the clock.
- Runs at session start, after each assistant message, after `/compact`, on permission mode change, on vim
  mode toggle, on a `refreshInterval` tick, when a rate-limit window reaches `resets_at`, and when a warm
  prompt cache reaches `expires_at`. Debounced 300 ms; a run still in flight is cancelled by a new one.
- Output: multiple lines, ANSI colours, OSC 8 links. Width comes in `COLUMNS` (and `LINES`); keep lines
  at least 4 columns narrower than the terminal or Claude Code cuts them with `…`; subtract 2 x padding too.
- Hidden while permission prompts and the help menu are open.
- stdin JSON fields (all used ones confirmed in the field table and full schema):
  `model.id`, `model.display_name`; `cwd`, `workspace.current_dir`, `workspace.project_dir`,
  `workspace.added_dirs`, `workspace.git_worktree`, `workspace.repo.{host,owner,name}`;
  `cost.total_cost_usd`, `cost.total_duration_ms`, `cost.total_api_duration_ms`,
  `cost.total_lines_added`, `cost.total_lines_removed`;
  `context_window.total_input_tokens`, `.total_output_tokens`, `.context_window_size`,
  `.used_percentage`, `.remaining_percentage`, `.current_usage.{input_tokens,output_tokens,
  cache_creation_input_tokens,cache_read_input_tokens}`; `exceeds_200k_tokens`; `fast_mode`;
  `effort.level` (low, medium, high, xhigh, max); `thinking.enabled`;
  `rate_limits.five_hour.{used_percentage,resets_at}`, `rate_limits.seven_day.{...}`,
  `rate_limits.spend_limit.{used_percentage,resets_at,used_usd,limit_usd,period}`;
  `prompt_cache.{warm,caching_observed,ttl,expires_at,requests,misses,expected_rebuilds,hit_ratio,
  cache_write_tokens,miss_recache_tokens,last_miss_at,last_miss_cause,miss_causes,recache_tokens_if_cold}`
  (Claude Code 2.1.251+, absent until the first response, main conversation only);
  `session_id`, `session_name`, `prompt_id`, `transcript_path`, `version`, `output_style.name`,
  `vim.mode`, `agent.name`, `pr.{number,url,review_state,kind}`,
  `worktree.{name,path,branch,original_cwd,original_branch}`.
- `used_percentage` is `total_input_tokens` as a percentage of the auto-compact window (or of the full
  window when auto-compact is off) since 2.1.336; before that, of `context_window_size`.
- `hit_ratio` = cache read tokens / all input tokens this session (reads + writes + uncached input).
  This is the ratio the status line wants, so the script uses the real field.
- `rate_limits` only for Pro, Max and Ultra subscribers (or behind a gateway with a spend limit), only
  after the first response; each window may be absent; Claude Code drops a window once `resets_at` passes.
- The page recommends caching slow git calls per `session_id`; the script does that (5 s).

Earlier assumption corrected: cache warm/cold, hit ratio and time to cold do NOT have to be computed
from the transcript on current versions; `prompt_cache` provides them. The transcript computation is kept
as a fallback for Claude Code older than 2.1.251.

## Prompt cache TTL: https://code.claude.com/docs/en/prompt-caching.md

- Two TTLs: 5 minutes and 1 hour. Claude Code picks per request.
- Default: on a Claude subscription within plan usage, the main conversation gets one hour (plus some
  server-controlled helpers); subagents, compaction and other requests get five minutes. With an API key,
  a cloud provider, or once usage credits are in use past the plan limit, everything is five minutes.
- Overrides, highest first: `FORCE_PROMPT_CACHING_5M=1`, `CLAUDE_CODE_PROMPT_CACHE_TTL`, setting
  `promptCacheTtl`, (subagent frontmatter), `ENABLE_PROMPT_CACHING_1H=1`, then the default.
- One-hour writes are reported under `usage.cache_creation.ephemeral_1h_input_tokens`, five-minute ones
  under `ephemeral_5m_input_tokens`.
- `/usage` shows a "Prompt cache (main)" line with the same statistics.

So on a subscription (rate limits present) the main conversation's cache is one hour.

## Theme: https://code.claude.com/docs/en/terminal-config.md

- `~/.claude/themes/<slug>.json` with `name`, `base` (dark, light, dark-daltonized, light-daltonized,
  dark-ansi, light-ansi), `overrides`. Select as `custom:<slug>`. Hot reload; restart once if the folder
  did not exist at start.
- Values: `#rrggbb`, `#rgb`, `rgb(r,g,b)`, `ansi256(n)`, `ansi:<name>`. Unknown tokens and bad values
  are ignored.
- Tokens: claude, text, inverseText, inactive, subtle, suggestion, permission, remember; success, error,
  warning (also the auto mode indicator), merged; promptBorder, planMode, autoAccept, bashBorder, ide,
  fastMode, effortUltra; diffAdded, diffRemoved, diffAddedDimmed, diffRemovedDimmed, diffAddedWord,
  diffRemovedWord; userMessageBackground, userMessageBackgroundHover, bashMessageBackgroundColor,
  memoryBackgroundColor, selectionBg, composerSidebarBackground; rate_limit_fill, rate_limit_empty,
  briefLabelYou, briefLabelClaude; shimmer pairs for claude, warning, permission, promptBorder, inactive,
  fastMode; `<color>_FOR_SUBAGENTS_ONLY` (8); `rainbow_<color>` and `_shimmer` (7).

## Permission modes: https://code.claude.com/docs/en/permission-modes.md

- Shift+Tab cycles default, acceptEdits, plan, then optional modes (bypassPermissions first, auto last).
- Mode line text: gray `⏸ manual mode on` for default; `⏵⏵ accept edits on`, `⏸ plan mode on`,
  `⏵⏵ auto mode on`, `⏵⏵ don't ask on`, `⏵⏵ bypass permissions on`.
- bypassPermissions must be enabled at launch (`--dangerously-skip-permissions`,
  `--permission-mode bypassPermissions`, `--allow-dangerously-skip-permissions`, or
  `permissions.defaultMode` in user, --settings or managed settings; project settings cannot). It refuses
  to start as root. Deny rules, critical-path `rm` prompts and a few safeguards still apply.

Which token colours the mode line is not in the docs. Checked in the Claude Code package installed on
the build machine (`@anthropic-ai/claude-code` 2.1.42, `cli.js`, read only): the mode colour function returns
`text` for default, `planMode` for plan, `autoAccept` for acceptEdits, `error` for bypassPermissions and
`error` for dontAsk; the line is built as glyph, space, mode title lowercased, " on", then the
"(shift+tab to cycle)" hint with `dimColor`, which dims the same colour. This matches a screenshot of a real session
(the whole line red, the hint lighter). 2.1.42 is older than the documented 2.1.33x; the docs now call
the default mode line gray, so it may use `inactive` today. Auto mode's `warning` is from the docs.

## Settings: https://code.claude.com/docs/en/settings-reference.md

- `spinnerVerbs {mode: append|replace, verbs}`; `spinnerTipsOverride {tips, tipsFile, label,
  excludeDefault}` (tip objects with id/text/cooldownSessions/priority need 2.1.247+, honoured from user
  settings); `prefersReducedMotion`; `promptCacheTtl`; `skipDangerousModePermissionPrompt`;
  `statusLine` as above.

## Auto-compact window: https://code.claude.com/docs/en/model-config.md (auto-compact sections)

- Without a configured window, Claude Code compacts at the model's context limit, except on native 1M
  models, where `auto` compacts near 400K. That is why the status line shows the percentage (to
  compaction) and the raw token count over the full window side by side.

## Not reachable

- claudeissues.com issue pages (bypass indicator colour, theme token requests): refused, robots.txt
  could not be read. Not retried through any copy or cache.
- tweakcc README on cdn.jsdelivr.net: read; it does not say which token colours the mode line.

## Transcript format (for the fallback)

No real transcript was available to inspect. The fallback assumes the long-standing layout: one JSON
object per line, `type: "assistant"` entries with `timestamp` (ISO 8601) and `message.id`,
`message.usage.{input_tokens,cache_creation_input_tokens,cache_read_input_tokens,cache_creation.*}`,
`isSidechain` on subagent turns, and several lines per response sharing one `message.id`. Tested only
against the fake transcript in `test/run.sh`.
