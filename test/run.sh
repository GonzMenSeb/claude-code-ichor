#!/usr/bin/env bash
# Test the Ichor status line against fake sessions.
#   test/run.sh            build fixture repos, run every state, write test/out/<state>.ansi
#   test/run.sh --show     also print each result to the terminal
# Needs bash 5, jq and git. Writes only under $ICHOR_FIX (default /tmp/ichor-sl-fixtures) and test/out.
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
sl="$here/../statusline.sh"
out="$here/out"; mkdir -p "$out"
F=${ICHOR_FIX:-/tmp/ichor-sl-fixtures}
NOW=1797348600            # 2026-12-15 10:30 in Bogota (UTC-5); the script reads it from ICHOR_SL_NOW
export ICHOR_SL_NOW=$NOW ICHOR_SL_NOCACHE=1
# the plain states run with the pulse off (the design pages animate the bars themselves). The beat-N
# states below are real heartbeat frames with the pulse on, run at BEAT+N seconds: bars of 12, 2 and 4
# filled cells, so beat-0 to beat-11 are whole cycles of every bar and the frames loop cleanly.
export ICHOR_SL_PULSE=0 LC_ALL=C.UTF-8   # '.' in EPOCHREALTIME, and ${#line} counts characters
BEAT=$(( NOW - NOW % 12 ))

# ------------------------------------------------------------------ fixture repositories
build_repos() {
  rm -rf "$F"; mkdir -p "$F/remotes" "$F/work"
  export GIT_AUTHOR_NAME=Mendo GIT_AUTHOR_EMAIL=mendo@example.invalid
  export GIT_COMMITTER_NAME=Mendo GIT_COMMITTER_EMAIL=mendo@example.invalid
  local g="git -c init.defaultBranch=main -c advice.detachedHead=false -c protocol.version=1"

  # proxy-pool: a branch that is 2 ahead and 1 behind its upstream, with 3 changed files
  $g init -q --bare "$F/remotes/proxy-pool.git"
  $g init -q "$F/work/proxy-pool"; cd "$F/work/proxy-pool"
  mkdir -p proxy_pool tests charts/edge
  printf 'class HealthChecker:\n    pass\n' > proxy_pool/health.py
  printf 'max_failures = 1\n' > config.toml
  printf 'def test_ok():\n    assert True\n' > tests/test_health.py
  printf 'replicas: 3\n' > charts/edge/values.yaml
  $g add -A; $g commit -qm 'proxy pool'
  $g remote add origin "$F/remotes/proxy-pool.git"; $g push -q -u origin main
  $g switch -qc fix/health-threshold; $g push -q -u origin fix/health-threshold
  # a teammate pushes one commit to the branch
  $g clone -q -b fix/health-threshold "$F/remotes/proxy-pool.git" "$F/work/teammate"
  (cd "$F/work/teammate" && printf '# probe timeout\n' >> proxy_pool/health.py && $g commit -qam 'probe timeout' && $g push -q)
  git fetch -q origin
  printf 'max_failures = 3\n' > config.toml;            $g commit -qam 'three strikes'
  printf 'def test_three():\n    pass\n' >> tests/test_health.py; $g commit -qam 'test three strikes'
  printf '    failures = {}\n' >> proxy_pool/health.py   # modified
  printf 'replicas: 4\n' > charts/edge/values.yaml        # modified
  printf 'notes\n' > NOTES.md                             # untracked
  # a linked worktree, as a Claude Code worktree session creates it
  $g worktree add -q -b worktree-health-threshold .claude/worktrees/health-threshold
  printf '# wip\n' >> .claude/worktrees/health-threshold/proxy_pool/health.py
  # a plain linked worktree on its own branch, next to the main checkout
  $g worktree add -q -b hotfix/egress-dns "$F/work/proxy-pool-hotfix" main
  printf 'resolver 10.0.0.2\n' > "$F/work/proxy-pool-hotfix/resolver.conf"

  # edge-gateway: clean, in sync with its upstream
  $g init -q --bare "$F/remotes/edge-gateway.git"
  $g init -q "$F/work/edge-gateway"; cd "$F/work/edge-gateway"
  printf 'listen 443\n' > gateway.conf; $g add -A; $g commit -qm init
  $g remote add origin "$F/remotes/edge-gateway.git"; $g push -q -u origin main
}

# ------------------------------------------------------------------ fake transcript (older Claude Code, no prompt_cache)
build_transcript() {
  local t="$F/transcript.jsonl" i ts
  : > "$t"
  # 18 assistant turns; the first writes the cache, later ones mostly read it. Each response is
  # written twice (two content blocks), as Claude Code does, to check that usage is counted once.
  for i in $(seq 1 18); do
    ts=$(date -u -d "@$(( NOW - 3600 + i * 140 ))" +%Y-%m-%dT%H:%M:%S.123Z)
    local cw=$(( i == 1 ? 21000 : 2600 )) cr=$(( i == 1 ? 0 : 20000 + i * 5200 )) in=$(( 3 + i % 4 ))
    for blk in 1 2; do
      jq -cn --arg ts "$ts" --arg id "msg_$i" --argjson in $in --argjson cw $cw --argjson cr $cr '{
        type:"assistant", isSidechain:false, timestamp:$ts,
        message:{id:$id, role:"assistant", usage:{input_tokens:$in, cache_creation_input_tokens:$cw,
          cache_read_input_tokens:$cr, output_tokens:420,
          cache_creation:{ephemeral_1h_input_tokens:$cw, ephemeral_5m_input_tokens:0}}}}' >> "$t"
    done
    jq -cn --arg ts "$ts" '{type:"user", timestamp:$ts, message:{role:"user", content:"ok"}}' >> "$t"
  done
  # a subagent's turn in the same file must not count
  jq -cn --arg ts "$(date -u -d "@$NOW" +%Y-%m-%dT%H:%M:%S.000Z)" '{type:"assistant", isSidechain:true, timestamp:$ts,
    message:{id:"msg_side", usage:{input_tokens:90000, cache_creation_input_tokens:0, cache_read_input_tokens:0, output_tokens:10}}}' >> "$t"
}

# ------------------------------------------------------------------ payloads
# base payload, then a jq filter per state
base() {
  jq -n --arg cwd "$F/work/proxy-pool" --argjson now $NOW '{
    cwd:$cwd, session_id:"test-ichor", transcript_path:"/nonexistent.jsonl", version:"2.1.338",
    model:{id:"sonnet-5-5", display_name:"Sonnet 5.5"},
    workspace:{current_dir:$cwd, project_dir:$cwd, added_dirs:[],
               repo:{host:"github.com", owner:"tesote", name:"proxy-pool"}},
    output_style:{name:"default"},
    cost:{total_cost_usd:7.03, total_duration_ms:1860000, total_api_duration_ms:412000,
          total_lines_added:563, total_lines_removed:45},
    context_window:{total_input_tokens:142318, total_output_tokens:1840, context_window_size:200000,
          used_percentage:71, remaining_percentage:29,
          current_usage:{input_tokens:6, output_tokens:1840, cache_creation_input_tokens:2412, cache_read_input_tokens:139900}},
    exceeds_200k_tokens:false,
    prompt_cache:{warm:true, caching_observed:true, ttl:"1h", expires_at:($now + 47*60 + 12),
          requests:38, misses:1, expected_rebuilds:0, hit_ratio:0.962, cache_write_tokens:188000,
          recache_tokens_if_cold:142318},
    fast_mode:false, effort:{level:"xhigh"}, thinking:{enabled:true},
    rate_limits:{five_hour:{used_percentage:34.2, resets_at:($now + 2*3600 + 10*60 + 20)},
                 seven_day:{used_percentage:58.4, resets_at:($now + 3*86400 + 4*3600 + 300)}}
  }'
}
declare -A STATE COLS STYLE
STATE[fresh]='.workspace.current_dir=$F+"/work/edge-gateway" | .cwd=.workspace.current_dir | .workspace.project_dir=.cwd
  | .workspace.repo.name="edge-gateway" | .cost={total_cost_usd:0,total_duration_ms:4000,total_api_duration_ms:0,total_lines_added:0,total_lines_removed:0}
  | .context_window={total_input_tokens:0,total_output_tokens:0,context_window_size:200000,used_percentage:null,remaining_percentage:null,current_usage:null}
  | del(.prompt_cache) | del(.rate_limits)'
STATE[mid]='.'
STATE[ctx-near]='.context_window.total_input_tokens=186402 | .context_window.used_percentage=93
  | .cost.total_lines_added=1208 | .cost.total_lines_removed=310 | .rate_limits.five_hour.used_percentage=41.6'
STATE[ctx-warm]='.context_window.total_input_tokens=158300 | .context_window.used_percentage=79'
STATE[limit-close]='.rate_limits.five_hour={used_percentage:91.7, resets_at:($now + 38*60 + 5)}
  | .rate_limits.seven_day={used_percentage:81.2, resets_at:($now + 86400 + 6*3600 + 120)}
  | .context_window.total_input_tokens=96120 | .context_window.used_percentage=48'
STATE[cache-cooling]='.prompt_cache.expires_at=($now + 4*60 + 30)'
STATE[cache-cold]='.prompt_cache.warm=false | .prompt_cache.expires_at=null | .prompt_cache.hit_ratio=0.88'
STATE[worktree]='.workspace.current_dir=$F+"/work/proxy-pool/.claude/worktrees/health-threshold" | .cwd=.workspace.current_dir
  | .workspace.git_worktree="health-threshold"
  | .worktree={name:"health-threshold", path:.cwd, branch:"worktree-health-threshold",
               original_cwd:($F+"/work/proxy-pool"), original_branch:"fix/health-threshold"}
  | .cost.total_lines_added=88 | .cost.total_lines_removed=12
  | .context_window.total_input_tokens=38900 | .context_window.used_percentage=19'
STATE[git-worktree]='.workspace.current_dir=$F+"/work/proxy-pool-hotfix" | .cwd=.workspace.current_dir
  | .workspace.git_worktree="proxy-pool-hotfix" | .cost.total_lines_added=14 | .cost.total_lines_removed=3
  | .context_window.total_input_tokens=22800 | .context_window.used_percentage=11'
STATE[subdir]='.workspace.current_dir=$F+"/work/proxy-pool/charts/edge" | .cwd=.workspace.current_dir'
STATE[pr]='.pr={number:412, url:"https://github.com/tesote/proxy-pool/pull/412", review_state:"pending"}'
STATE[narrow]='.'
STATE[tiny]='.rate_limits.seven_day.used_percentage=81'
STATE[no-limits]='del(.rate_limits)'
STATE[fallback]='del(.prompt_cache) | .version="2.1.200" | .transcript_path=$F+"/transcript.jsonl"'
STATE[style-line]='.'
STATE[style-stack]='.'
for i in {0..11}; do STATE[beat-$i]="${STATE[ctx-near]} | .context_window.used_percentage=96 | .context_window.total_input_tokens=192000 | .rate_limits.five_hour.used_percentage=25 | .rate_limits.seven_day.used_percentage=67"; done
COLS=([narrow]=92 [tiny]=64)
STYLE=([style-line]=line [style-stack]=stack)

payload() { base | jq --arg F "$F" --argjson now $NOW "${STATE[$1]}"; }

# ------------------------------------------------------------------ run
[[ ${1:-} == --keep ]] || { build_repos >/dev/null 2>"${F%/}.log" || { cat "${F%/}.log"; exit 1; }; build_transcript; }
order=(fresh mid ctx-warm ctx-near limit-close cache-cooling cache-cold worktree git-worktree subdir pr narrow tiny no-limits fallback style-line style-stack
       beat-{0..11})
for s in "${order[@]}"; do
  payload "$s" > "$out/$s.json"
  t0=$EPOCHREALTIME
  pulse=0 at=$NOW; [[ $s == beat-* ]] && pulse=1 at=$(( BEAT + ${s#beat-} ))
  COLUMNS=${COLS[$s]:-124} ICHOR_SL_STYLE=${STYLE[$s]:-ledger} ICHOR_SL_PULSE=$pulse ICHOR_SL_NOW=$at \
    "$sl" < "$out/$s.json" > "$out/$s.ansi"
  t1=$EPOCHREALTIME
  ms=$(( (${t1/./} - ${t0/./}) / 1000 ))
  printf '%-14s cols=%-4s %3d ms\n' "$s" "${COLS[$s]:-124}" "$ms"
  [[ ${1:-} == --show || ${2:-} == --show ]] && { cat "$out/$s.ansi"; echo; }
done
# plain-text copies, for checking widths and wording
for f in "$out"/*.ansi; do sed -E 's/\x1b\[[0-9;]*m//g' "$f" > "${f%.ansi}.txt"; done

# ------------------------------------------------------------------ width check
# Every ledger state, with the pulse off and on, at widths from 36 to 220 columns: each line must be
# at most COLUMNS - 4 (Claude Code cuts longer lines) and at most ICHOR_SL_MAXW (120) characters.
fail=0 checked=0
for s in "${order[@]}"; do
  [[ -n ${STYLE[$s]:-} ]] && continue        # the two rejected layouts are shown cut on purpose
  for w in 36 40 44 50 56 60 64 69 70 75 80 86 92 99 100 104 110 118 124 140 160 200 220; do
    for pulse in 0 1; do
      max=$(( w - 4 )); (( max > 120 )) && max=120
      while IFS= read -r line; do
        (( checked++ )) || true
        (( ${#line} > max )) && { printf 'FAIL %s at %d cols (pulse %d): %d > %d\n  %s\n' "$s" "$w" "$pulse" "${#line}" "$max" "$line"; fail=1; }
      done < <(COLUMNS=$w ICHOR_SL_PULSE=$pulse "$sl" < "$out/$s.json" | sed -E 's/\x1b\[[0-9;]*m//g')
    done
  done
done
(( fail )) && { echo "width check failed"; exit 1; }
printf 'width check: %d lines, all fit\n' "$checked"
