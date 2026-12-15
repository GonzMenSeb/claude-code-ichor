#!/usr/bin/env bash
# ~/.claude/ichor/statusline.sh  -  Ichor status line for Claude Code (installed by install.sh)
#
# Two lines, read left to right:
#   1  place    project, branch and git state, worktree, lines changed  |  model and effort
#   2  budget   context window, 5-hour and 7-day limits                 |  prompt cache
#
# Reads the session JSON Claude Code sends on stdin. Needs bash 5, jq and git.
# No network. One jq call per run; git runs at most every 5 seconds per session.
# Meant to run every second (refreshInterval 1) for the heartbeat on the bars; a run takes about 15 ms.
#
# Optional environment:
#   ICHOR_SL_MAXW=120     widest the two lines may get (keeps the block compact in a wide Ghostty window)
#   ICHOR_SL_PADDING=0    set to the same value as statusLine.padding in settings.json
#   ICHOR_SL_COST=1       also show the session's estimated cost before the model
#   ICHOR_SL_STYLE=ledger ledger (default) | line | stack   (the three explored layouts)
#   ICHOR_SL_PULSE=0      no heartbeat on the bars (see bar() below)
#   ICHOR_SL_NOW, ICHOR_SL_NOCACHE=1   for tests: fixed clock, no git/transcript cache

export LC_ALL=C.UTF-8            # '.' as decimal point, and ${#var} counts characters
input=$(cat)
now=${ICHOR_SL_NOW:-$EPOCHSECONDS}
cols=${COLUMNS:-120}
style=${ICHOR_SL_STYLE:-ledger}

# ---------------------------------------------------------------- read the JSON (one jq call)
IFS=$'\x1f' read -r model effort cwd proj wt_name git_wt ctx_pct ctx_in ctx_size \
  added removed r5 r5_at r7 r7_at pc pc_warm pc_hit pc_exp pc_ttl pc_rebuild \
  transcript sid cost pr_num < <(
  jq -r '[
    (.model.display_name // "Claude"),
    (.effort.level // ""),
    (.workspace.current_dir // .cwd // ""),
    (.workspace.project_dir // ""),
    (.worktree.name // ""),
    (.workspace.git_worktree // ""),
    (.context_window.used_percentage | if . == null then "" else floor end),
    (.context_window.total_input_tokens // 0),
    (.context_window.context_window_size // 200000),
    (.cost.total_lines_added // 0),
    (.cost.total_lines_removed // 0),
    (.rate_limits.five_hour.used_percentage | if . == null then "" else round end),
    (.rate_limits.five_hour.resets_at // ""),
    (.rate_limits.seven_day.used_percentage | if . == null then "" else round end),
    (.rate_limits.seven_day.resets_at // ""),
    (if .prompt_cache then 1 else "" end),
    (.prompt_cache.warm // false),
    (.prompt_cache.hit_ratio | if . == null then "" else (. * 100 | round) end),
    (.prompt_cache.expires_at // ""),
    (.prompt_cache.ttl // ""),
    (.prompt_cache.recache_tokens_if_cold // ""),
    (.transcript_path // ""),
    (.session_id // "nosession"),
    (.cost.total_cost_usd // 0),
    (.pr.number // "")
  ] | map(tostring) | join("\u001f")' <<<"$input" 2>/dev/null
)
[[ -z $model ]] && { printf 'statusline: could not read JSON\n'; exit 0; }
has_rl=; [[ -n $r5 || -n $r7 ]] && has_rl=1

# ---------------------------------------------------------------- palette (Ichor, truecolor)
IVORY='242;235;233'; BONE='217;207;207'; FOG='143;133;137'; LABEL='110;100;105'
MUTE='92;84;89';     SEAM='60;53;61';    COPPER='196;106;60'; ART='212;42;53'
LICHEN='127;154;106'; DUSK='123;134;168'; PLUM='180;107;158'; EMBER='196;135;106'
PLUM_HI='208;140;188'; DUSK_HI='146;159;198'     # ANSI 13 and 12 of the Ichor terminal palette
# What each hue means here, so colours never compete with red (red = a limit is close):
#   plum    where you are on disk: the project folder, a linked worktree
#   dusk    which line of history: the branch, its pull request
#   lichen  your own work not yet shipped: commits to push, lines added; a warm cache
#   ember   other people's work you do not have yet: commits to pull
#   copper  the last stretch before the prompt cache goes cold
#   oxblood the filled part of a bar (a deep red: the bar is a gauge, not a warning)
#   alarm   a percentage at 90% or more: compact, or slow down. Also the shoulders of the heartbeat band
E=$'\e'

# glyphs (Nerd Font icons and box drawing; MonaspiceNe Nerd Font has them all)
G_DIR=$''  G_BRANCH=$''  G_TREE=$''
G_UP=$'⇡'   G_DN=$'⇣'      G_ON=$'━'  G_OFF=$'─'
G_DOT=$'●'  G_RING=$'○'    G_MID=$'·' G_ELL=$'…'  G_MINUS=$'−'

# ---------------------------------------------------------------- tiny builders
# Each segment is built into S (with colour) and P (plain, for measuring width).
S=; P=
c() { S+="${E}[38;2;${1}m${3:+${E}[1m}$2${E}[0m"; P+=$2; }     # c <rgb> <text> [bold]
sp() { S+=' '; P+=' '; }

# Bars (context, 5h, 7d) fill with one deep red, oxblood, on a seam track. The bar shows how much is used;
# the percentage beside it says when that matters: bone until 90%, alarm red from 90%.
#
# Heartbeat: once every 2 seconds a lighter band passes over the red, like the claudeShimmer
# reflection on the spinner verb. A status line cannot animate by itself: Claude Code runs the script
# and shows what it prints, at most once a second (statusLine.refreshInterval: 1). So each run works
# out its frame from the clock. On even seconds the bars carry the band, on odd seconds they are plain
# red. From one beat to the next the band moves along the fill, so over a few beats it crosses the
# bar from the empty end to the tip and starts again. All bars beat together.
# ICHOR_SL_PULSE=0 turns it off (then set refreshInterval back to 30).
BLOOD_R=110;  BLOOD_G=15;  BLOOD_B=23      # fill, oxblood   #6e0f17 (a deep red)
ART_R=212;    ART_G=42;    ART_B=53        # band shoulders  #d42a35 (arterial)
ALARM_R=255;  ALARM_G=69;  ALARM_B=69      # percentage from 90%  #ff4545
ROSE_R=246;   ROSE_G=206;  ROSE_B=203      # band centre     #f6cecb, a pale rose
FILL="$BLOOD_R;$BLOOD_G;$BLOOD_B"; ALARM="$ALARM_R;$ALARM_G;$ALARM_B"
beat=-1                                    # which beat this frame shows; -1 = a plain frame
[[ ${ICHOR_SL_PULSE:-1} != 0 ]] && (( now % 2 == 0 )) && beat=$(( now / 2 ))
lvl() {   # LV = text colour for a percentage: bone, alarm from 90
  if (( $1 >= 90 )); then LV=$ALARM; else LV=$BONE; fi
}
bar() {   # bar <pct> <cells>: heavy rule for the used part, light rule for the rest
  local on=$(( ($1 * $2 + 50) / 100 )) i b n pos d t
  (( $1 > 0 && on == 0 )) && on=1; (( on > $2 )) && on=$2
  if (( beat < 0 || on == 0 )); then
    printf -v b '%*s' "$on" ''
    [[ -n $b ]] && c "$FILL" "${b// /$G_ON}"
  else
    # n stops per pass, one per two cells and at most 4; this beat's band centre sits in the middle of
    # stop beat%n, in tenths of a cell. Cells within 1.5 cells of it are lit, eased: red, alarm, pale rose.
    n=$(( (on + 1) / 2 )); (( n > 4 )) && n=4
    pos=$(( on * 10 * (2 * (beat % n) + 1) / (2 * n) ))
    for (( i = 0; i < on; i++ )); do
      d=$(( i * 10 + 5 - pos )); (( d < 0 )) && d=$(( -d ))
      if (( d >= 15 )); then c "$FILL" "$G_ON"; continue; fi
      t=$(( (15 - d) * 1000 / 15 )); t=$(( t * t * (3000 - 2 * t) / 1000000 ))   # smoothstep, 0..1000
      if (( t < 500 )); then t=$(( t * 2 ))
        RGB="$(( BLOOD_R + (ART_R - BLOOD_R) * t / 1000 ));$(( BLOOD_G + (ART_G - BLOOD_G) * t / 1000 ));$(( BLOOD_B + (ART_B - BLOOD_B) * t / 1000 ))"
      else t=$(( t * 2 - 1000 ))
        RGB="$(( ART_R + (ROSE_R - ART_R) * t / 1000 ));$(( ART_G + (ROSE_G - ART_G) * t / 1000 ));$(( ART_B + (ROSE_B - ART_B) * t / 1000 ))"
      fi
      c "$RGB" "$G_ON"
    done
  fi
  printf -v b '%*s' $(( $2 - on )) ''
  [[ -n $b ]] && c "$SEAM" "${b// /$G_OFF}"
}
kfmt() {  # 142318 -> 142k, 8400 -> 8.4k, 1000000 -> 1M
  local n=$1
  if   (( n >= 1000000 )); then local d=$(( (n + 50000) / 100000 )); (( d % 10 )) && printf '%d.%dM' $((d/10)) $((d%10)) || printf '%dM' $((d/10))
  elif (( n >= 10000 ));   then printf '%dk' $(( (n + 500) / 1000 ))
  elif (( n >= 1000 ));    then local d=$(( (n + 50) / 100 )); printf '%d.%dk' $((d/10)) $((d%10))
  else printf '%dk' 0; fi
}
dfmt() {  # seconds -> 38m, 2h10m, 3d4h
  local s=$1; (( s < 0 )) && s=0
  if   (( s < 60 ));    then printf '<1m'
  elif (( s < 3600 ));  then printf '%dm' $(( s / 60 ))
  elif (( s < 86400 )); then printf '%dh%02dm' $(( s / 3600 )) $(( s % 3600 / 60 ))
  else printf '%dd%dh' $(( s / 86400 )) $(( s % 86400 / 3600 )); fi
}
trunc() { # trunc <text> <max>: cut long names with an ellipsis
  local t=$1 m=$2
  (( ${#t} > m )) && t="${t:0:m-1}$G_ELL"
  printf %s "$t"
}

rt=${XDG_RUNTIME_DIR:-/tmp}

# ---------------------------------------------------------------- git (cached 5 s per session and folder)
g_head=; g_ahead=0; g_behind=0; g_dirty=0; g_top=; g_common=; g_dir=; g_up=
git_read() {
  local line
  while IFS= read -r line; do
    case $line in
      '# branch.head '*)     g_head=${line#'# branch.head '} ;;
      '# branch.oid '*)      g_oid=${line#'# branch.oid '} ;;
      '# branch.upstream '*) g_up=1 ;;
      '# branch.ab '*)       line=${line#'# branch.ab +'}; g_ahead=${line%% *}; g_behind=${line##*-} ;;
      '#'*) ;;
      ?*) (( g_dirty++ )) ;;
    esac
  done < <(GIT_OPTIONAL_LOCKS=0 git -C "$cwd" status --porcelain=v2 --branch 2>/dev/null)
  [[ $g_head == '(detached)' ]] && g_head="@${g_oid:0:7}"
  { read -r g_top; read -r g_common; read -r g_dir; } < <(git -C "$cwd" rev-parse \
      --path-format=absolute --show-toplevel --git-common-dir --git-dir 2>/dev/null)
}
if [[ -n $cwd && -d $cwd ]]; then
  gcache="$rt/ichor-sl-git-$sid"
  fresh=
  if [[ -z $ICHOR_SL_NOCACHE && -r $gcache ]]; then
    { IFS= read -r c_time; IFS= read -r c_cwd; } < "$gcache"
    [[ $c_cwd == "$cwd" ]] && (( now - c_time < 5 )) && fresh=1
  fi
  if [[ -n $fresh ]]; then
    { read -r _; read -r _; IFS=$'\x1f' read -r g_head g_ahead g_behind g_dirty g_top g_common g_dir g_up; } < "$gcache"
  else
    git_read
    [[ -z $ICHOR_SL_NOCACHE ]] && printf '%s\n%s\n%s\x1f%s\x1f%s\x1f%s\x1f%s\x1f%s\x1f%s\x1f%s\n' \
      "$now" "$cwd" "$g_head" "$g_ahead" "$g_behind" "$g_dirty" "$g_top" "$g_common" "$g_dir" "$g_up" > "$gcache" 2>/dev/null
  fi
fi

# namespace: the repository's folder name (the main checkout, also from inside a linked worktree),
# plus the sub-folder when Claude is working below the top level. Outside git: the folder name.
if [[ -n $g_common ]]; then
  root=${g_common%/.git}; [[ $root == "$g_common" ]] && root=${g_common%.git}
  ns=${root##*/}
  sub=
  if [[ -n $g_top && $cwd != "$g_top" && $cwd == "$g_top"/* ]]; then
    sub=${cwd#"$g_top"/}                                   # charts/edge
    [[ $sub == */*/* ]] && sub="$G_ELL/${sub#"${sub%/*/*}"/}"   # a/b/c/d -> …/c/d
  fi
else
  ns=${cwd##*/}; [[ -z $ns ]] && ns=${proj##*/}; sub=
fi
# worktree: the JSON names it (worktree.name for a worktree session, workspace.git_worktree for any
# linked worktree); if neither is there, git tells us when --git-dir differs from --git-common-dir
wt=${wt_name:-$git_wt}
[[ -z $wt && -n $g_dir && -n $g_common && $g_dir != "$g_common" ]] && wt=${g_top##*/}
# a worktree session names its branch worktree-<name>: then one label says both things
wt_branch=; [[ -n $wt && ( $g_head == "worktree-$wt" || $g_head == "$wt" ) ]] && wt_branch=1

# ---------------------------------------------------------------- prompt cache
# Claude Code 2.1.251+ sends prompt_cache. Older versions: computed from the transcript JSONL.
c_state=; c_hit=$pc_hit; c_left=; c_ttl=$pc_ttl; c_src=json
if [[ -n $pc ]]; then
  if [[ $pc_warm == true && -n $pc_exp ]]; then c_state=warm; c_left=$(( pc_exp - now )); else c_state=cold; fi
elif [[ -n $transcript && -r $transcript ]]; then
  c_src=transcript
  key=$(stat -c '%s:%Y' "$transcript" 2>/dev/null)
  tcache="$rt/ichor-sl-tx-$sid"; row=
  if [[ -z $ICHOR_SL_NOCACHE && -r $tcache ]]; then
    { IFS= read -r k; IFS= read -r row; } < "$tcache"; [[ $k != "$key" ]] && row=
  fi
  if [[ -z $row ]]; then
    row=$(jq -rs '
      map(select(.type == "assistant" and (.isSidechain | not) and .message.usage != null))
      | unique_by(.message.id) | sort_by(.timestamp)
      | (map(.message.usage)) as $u
      | ($u | map(.input_tokens // 0) | add // 0) as $in
      | ($u | map(.cache_creation_input_tokens // 0) | add // 0) as $cw
      | ($u | map(.cache_read_input_tokens // 0) | add // 0) as $cr
      | (map(select((.message.usage.cache_read_input_tokens // 0) + (.message.usage.cache_creation_input_tokens // 0) > 0)) | last) as $l
      | (map(select(.message.usage.cache_creation != null and (.message.usage.cache_creation_input_tokens // 0) > 0)) | last
         | .message.usage.cache_creation
         | if . == null then "" elif (.ephemeral_1h_input_tokens // 0) > 0 then "1h" elif (.ephemeral_5m_input_tokens // 0) > 0 then "5m" else "" end) as $ttl
      | [ (if ($in + $cw + $cr) > 0 then ($cr * 100 / ($in + $cw + $cr) | round) else "" end),
          (if $l then ($l.timestamp | sub("\\.[0-9]+"; "") | fromdateiso8601) else "" end),
          $ttl ] | map(tostring) | join("\u001f")' "$transcript" 2>/dev/null)
    [[ -z $ICHOR_SL_NOCACHE && -n $row ]] && printf '%s\n%s\n' "$key" "$row" > "$tcache" 2>/dev/null
  fi
  IFS=$'\x1f' read -r c_hit last_ts c_ttl <<<"$row"
  if [[ -n $last_ts ]]; then
    # TTL: from the last cache write in the transcript; otherwise the documented default, which is
    # one hour for the main conversation on a subscription within plan usage, five minutes otherwise
    if [[ -z $c_ttl ]]; then
      if   [[ -n $FORCE_PROMPT_CACHING_5M ]]; then c_ttl=5m
      elif [[ -n $CLAUDE_CODE_PROMPT_CACHE_TTL ]]; then c_ttl=$CLAUDE_CODE_PROMPT_CACHE_TTL
      elif [[ -n $has_rl || -n $ENABLE_PROMPT_CACHING_1H ]]; then c_ttl=1h
      else c_ttl=5m; fi
    fi
    ttl_s=300; [[ $c_ttl == 1h ]] && ttl_s=3600
    c_left=$(( last_ts + ttl_s - now ))
    if (( c_left > 0 )); then c_state=warm; else c_state=cold; c_left=; fi
  fi
fi
# "cooling": the last stretch before the cache goes cold (5 minutes of a 1 h TTL, 1 minute of 5 m)
cool=300; [[ $c_ttl == 5m ]] && cool=60
[[ $c_state == warm ]] && (( c_left <= cool )) && c_state=cooling

# ---------------------------------------------------------------- segments
# Every seg_* function fills S/P; the layout below decides which ones to use at which width.
seg_ns() {        # folder name, and sub-folder when below the repo root; $1 = max name length, drops the sub-folder
  S=; P=; c "$PLUM" "$G_DIR"; sp
  if [[ -n $1 ]]; then c "$PLUM_HI" "$(trunc "$ns" "$1")" b; return; fi
  c "$PLUM_HI" "$ns" b
  [[ -n $sub ]] && c "$PLUM" "/$sub"
}
seg_git() {       # branch, ahead/behind, changed files, PR; $1 = max branch length, $2 = 1 for the name only
  S=; P=; [[ -z $g_head ]] && return
  # a worktree session's label stands in for its branch: the tree glyph and plum say "another checkout"
  if [[ -n $wt_branch ]]; then c "$PLUM" "$G_TREE"; sp; c "$PLUM_HI" "$(trunc "$wt" "$1")"
  else c "$DUSK" "$G_BRANCH"; sp; c "$DUSK_HI" "$(trunc "$g_head" "$1")"; fi
  [[ $2 == 1 ]] && return                                         # name only (very narrow panes)
  (( g_ahead  > 0 )) && { sp; c "$LICHEN" "$G_UP$g_ahead"; }     # outgoing: commits to push
  (( g_behind > 0 )) && { sp; c "$EMBER" "$G_DN$g_behind"; }     # incoming: commits to pull
  # uncommitted files stay grey: during an agent session they are nearly always there
  (( g_dirty  > 0 )) && { sp; c "$FOG" "~$g_dirty"; }
  [[ -n $pr_num ]] && { sp; c "$DUSK" "#$pr_num"; }
}
seg_wt() {        # linked worktree, in plum like the project folder: it is another folder on disk
  S=; P=; [[ -z $wt || -n $wt_branch ]] && return
  c "$PLUM" "$G_TREE"; sp; c "$PLUM_HI" "$(trunc "$wt" "$1")"
}
seg_diff() {      # lines added and removed this session
  S=; P=; (( added + removed == 0 )) && return
  c "$LICHEN" "+$added"; sp; c "$FOG" "$G_MINUS$removed"
}
seg_model() {     # model and effort; $1 = 1 to drop the effort
  S=; P=
  [[ -n $ICHOR_SL_COST ]] && { local d; printf -v d '$%.2f' "$cost"; c "$FOG" "$d"; c "$MUTE" "  "; }
  c "$BONE" "$model"
  [[ -n $effort && $1 != 1 ]] && { c "$LABEL" " $G_MID "; c "$FOG" "$effort"; }
}
seg_ctx() {       # $1 = bar cells (0 = no bar), $2 = show the window size
  S=; P=; local p=${ctx_pct:-0} col
  lvl "$p"; col=$LV
  c "$LABEL" "ctx"; sp
  (( $1 > 0 )) && { bar "$p" "$1"; sp; }
  if [[ -z $ctx_pct ]]; then c "$FOG" "$(kfmt "$ctx_size") free"; return; fi
  local pp; printf -v pp '%d%%' "$p"; c "$col" "$pp"; sp
  c "$BONE" "$(kfmt "$ctx_in")"
  [[ $2 == 1 ]] && c "$FOG" "/$(kfmt "$ctx_size")"
}
seg_rl() {        # seg_rl <label> <pct> <resets_at> <bar cells>
  S=; P=; [[ -z $2 ]] && return
  local p=$2 col pp; lvl "$p"; col=$LV
  c "$LABEL" "$1"; sp
  (( $4 > 0 )) && { bar "$p" "$4"; sp; }
  printf -v pp '%d%%' "$p"; c "$col" "$pp"
  # the reset time is a detail until the limit is close; then it is the thing you need
  [[ -n $3 ]] && { sp; c "$( (( p >= 90 )) && echo "$BONE" || echo "$FOG")" "$(dfmt $(( $3 - now )))"; }
}
seg_cache() {     # $1 = show the word "cache"
  S=; P=; [[ -z $c_state ]] && return
  [[ $1 == 1 ]] && { c "$LABEL" "cache"; sp; }
  case $c_state in
    warm)    c "$LICHEN" "$G_DOT" ;;
    cooling) c "$COPPER" "$G_DOT" ;;
    cold)    c "$FOG" "$G_RING" ;;
  esac
  [[ -n $c_hit ]] && { sp; c "$BONE" "$c_hit%"; }
  case $c_state in
    warm)    sp; c "$FOG" "$(dfmt "$c_left")" ;;
    cooling) sp; c "$COPPER" "$(dfmt "$c_left")" ;;
    cold)    sp; c "$FOG" "cold"
             # recache_tokens_if_cold: what the next turn writes back into the cache
             [[ -n $pc_rebuild && $1 == 1 ]] && { c "$MUTE" " $G_MID "; c "$FOG" "$(kfmt "$pc_rebuild") to rewrite"; } ;;
  esac
}

# ---------------------------------------------------------------- layout
W=$(( cols - 4 - 2 * ${ICHOR_SL_PADDING:-0} ))
(( W > ${ICHOR_SL_MAXW:-120} )) && W=${ICHOR_SL_MAXW:-120}

LS=; LP=
join() {          # join the segments named in "$@" with three spaces, skipping empty ones
  LS=; LP=; local f
  for f in "$@"; do
    eval "$f"
    [[ -z $P ]] && continue
    [[ -n $LP ]] && { LS+='   '; LP+='   '; }
    LS+=$S; LP+=$P
  done
}
OUT=()
row() {           # row <left array> <right array>: right side aligned to the edge when there is room
  local -n _l=$1 _r=$2
  join "${_l[@]}"; local ls=$LS lp=$LP
  join "${_r[@]}"; local rs=$LS rp=$LP
  if [[ -z $rp ]]; then (( ${#lp} > W )) && return 1; OUT+=("$ls"); return 0; fi
  local gap=$(( W - ${#lp} - ${#rp} ))
  (( gap < 3 )) && return 1
  local pad; printf -v pad '%*s' "$gap" ''
  OUT+=("$ls$pad$rs")
}

r7_quiet() { [[ -n $r7 ]] && (( r7 >= 75 )); }
case $style in
  line)    # explored: everything on one line
    join 'seg_ns' 'seg_git 24' 'seg_wt 18' 'seg_diff' 'seg_ctx 0 1' 'seg_rl 5h "$r5" "$r5_at" 0' \
         'seg_rl 7d "$r7" "$r7_at" 0' 'seg_cache 1' 'seg_model'
    printf '%s\n' "$LS"; exit 0 ;;
  stack)   # explored: three rows, one per question
    join 'seg_ns' 'seg_git 32' 'seg_wt 24' 'seg_diff';                       printf '%s\n' "$LS"
    join 'seg_ctx 10 1' 'seg_rl 5h "$r5" "$r5_at" 10' 'seg_rl 7d "$r7" "$r7_at" 10'; printf '%s\n' "$LS"
    join 'seg_model' 'seg_cache 1';                                          printf '%s\n' "$LS"
    exit 0 ;;
esac

# ledger (recommended): try the fullest tier first and fall back until both lines fit
R5='"$r5" "$r5_at"'; R7='"$r7" "$r7_at"'
tier=0; (( cols < 100 )) && tier=1; (( cols < 70 )) && tier=2
while :; do
  OUT=()
  case $tier in
    0) A=('seg_ns' 'seg_git 32' 'seg_wt 24' 'seg_diff');  B=('seg_model')
       C=('seg_ctx 12 1' "seg_rl 5h $R5 6" "seg_rl 7d $R7 6");  D=('seg_cache 1') ;;
    1) A=('seg_ns' 'seg_git 22' 'seg_wt 14' 'seg_diff');  B=('seg_model')
       C=('seg_ctx 8 1' "seg_rl 5h $R5 0" "seg_rl 7d $R7 0");   D=('seg_cache 0') ;;
    2) A=('seg_ns' 'seg_git 16' 'seg_wt 10');             B=('seg_model 1')
       C=('seg_ctx 0 0' "seg_rl 5h $R5 0");  r7_quiet && C+=("seg_rl 7d $R7 0");  D=('seg_cache 0') ;;
    3) A=('seg_ns' 'seg_git 12');  B=();  C=('seg_ctx 0 0' "seg_rl 5h $R5 0");  D=() ;;
    4) A=('seg_ns 16' 'seg_git 8 1');  B=();  C=('seg_ctx 0 0');  D=() ;;
    *) A=('seg_ns 12');  B=();  C=('seg_ctx 0 0');  D=()        # last resort: print it even if it is cut
       row A B || OUT+=("$LS"); row C D || OUT+=("$LS"); break ;;
  esac
  row A B && row C D && break
  (( tier++ ))
done
printf '%s\n' "${OUT[@]}"
