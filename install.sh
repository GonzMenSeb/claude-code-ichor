#!/usr/bin/env bash
# install.sh  -  put the Ichor look into Claude Code
#
#   ./install.sh               theme + status line + spinner verbs and tips
#   ./install.sh --no-pulse    same, without the heartbeat on the bars (status line refreshes every 30 s)
#   ./install.sh --no-spinner  leave Claude Code's own spinner verbs and tips alone
#   ./install.sh --theme-only  only the colour theme
#   ./install.sh --dry-run     show what would change, change nothing
#   ./install.sh --uninstall   take the Ichor keys out of settings.json and remove the files
#
# Writes only inside your Claude Code folder (CLAUDE_CONFIG_DIR, or ~/.claude):
#   themes/ichor.json, ichor/statusline.sh, and the keys theme, statusLine, spinnerVerbs,
#   and spinnerTipsOverride in settings.json. Other keys are kept.
#   settings.json is backed up first, next to itself, as settings.json.ichor-backup-<time>.
set -euo pipefail

here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
dir=${CLAUDE_CONFIG_DIR:-$HOME/.claude}
settings="$dir/settings.json"
sl_dst="$dir/ichor/statusline.sh"
theme_dst="$dir/themes/ichor.json"

pulse=1 spinner=1 statusline=1 dry= uninstall=
for a in "$@"; do
  case $a in
    --no-pulse)   pulse= ;;
    --no-spinner) spinner= ;;
    --theme-only) spinner= statusline= ;;
    --dry-run)    dry=1 ;;
    --uninstall)  uninstall=1 ;;
    -h|--help)    sed -n '2,15p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
    *) echo "install.sh: unknown option $a (see --help)" >&2; exit 2 ;;
  esac
done

say()  { printf '  %s\n' "$*"; }
warn() { printf '  ! %s\n' "$*" >&2; }
run()  { if [[ -n $dry ]]; then say "would run: $*"; else "$@"; fi; }

command -v jq >/dev/null || { echo "install.sh needs jq (Fedora: sudo dnf install jq; Debian: sudo apt install jq; macOS: brew install jq)" >&2; exit 1; }

# settings.json may be a symlink into a dotfiles repo: write through it instead of replacing it
write_settings() {   # $1 = new JSON
  if [[ -n $dry ]]; then
    say "would write $settings:"; printf '%s\n' "$1" | sed 's/^/      /'
    return
  fi
  if [[ -e $settings ]]; then
    local bak="$settings.ichor-backup-$(date +%Y%m%d-%H%M%S)"
    cp -p "$(readlink -f "$settings")" "$bak"
    say "backed up settings.json to $(basename "$bak")"
  fi
  printf '%s\n' "$1" > "$settings"
}

current_settings() {
  if [[ -s $settings ]]; then
    jq . "$settings" 2>/dev/null || { echo "install.sh: $settings is not valid JSON; fix it or move it away first" >&2; exit 1; }
  else
    echo '{}'
  fi
}

# ------------------------------------------------------------------ uninstall
if [[ -n $uninstall ]]; then
  echo "Removing Ichor from $dir"
  new=$(current_settings | jq '
      (if .theme == "custom:ichor" then del(.theme) else . end)
    | (if ((.statusLine.command // "") | test("ichor/statusline\\.sh")) then del(.statusLine) else . end)
    | (if ((.spinnerVerbs.verbs // []) | index("Clotting")) != null then del(.spinnerVerbs) else . end)
    | (if (.spinnerTipsOverride.label // "") == "Ichor tip" then del(.spinnerTipsOverride) else . end)')
  if [[ -e $settings ]]; then write_settings "$new"; fi
  for f in "$theme_dst" "$sl_dst"; do
    if [[ -e $f ]]; then run rm -f "$f"; say "removed $f"; fi
  done
  if [[ -d $dir/ichor && -z $dry ]]; then rmdir "$dir/ichor" 2>/dev/null || true; fi
  echo "Done. Claude Code goes back to its own theme and status line in the next session (or pick a theme in /theme)."
  exit 0
fi

# ------------------------------------------------------------------ checks
if [[ -n $statusline ]]; then
  (( BASH_VERSINFO[0] >= 5 )) || warn "the status line needs bash 5 (this shell is $BASH_VERSION; on macOS: brew install bash)"
  command -v git >/dev/null || warn "git not found: the status line will show no branch"
fi
if [[ $(id -u) == 0 ]]; then warn "running as root: this installs into root's Claude Code folder ($dir)"; fi

echo "Installing Ichor into $dir"

# ------------------------------------------------------------------ files
run mkdir -p "$dir/themes"
run install -m 644 "$here/themes/ichor.json" "$theme_dst"; say "theme      -> $theme_dst"
if [[ -n $statusline ]]; then
  run mkdir -p "$dir/ichor"
  run install -m 755 "$here/statusline.sh" "$sl_dst";    say "statusline -> $sl_dst"
fi

# ------------------------------------------------------------------ settings.json
add=$(jq -n --arg cmd "$sl_dst" --argjson pulse "${pulse:-0}" --argjson sl "${statusline:-0}" \
            --argjson sp "${spinner:-0}" --slurpfile ichor "$here/settings.ichor.json" '
  $ichor[0] as $i
  | {theme: $i.theme}
  + (if $sl == 1 then {statusLine: ($i.statusLine
        | .command = (if $pulse == 1 then $cmd else "ICHOR_SL_PULSE=0 " + $cmd end)
        | .refreshInterval = (if $pulse == 1 then 1 else 30 end))} else {} end)
  + (if $sp == 1 then {spinnerVerbs: $i.spinnerVerbs, spinnerTipsOverride: $i.spinnerTipsOverride} else {} end)')

old=$(current_settings)
if [[ -n $statusline ]] && old_cmd=$(jq -er '.statusLine.command // empty' <<<"$old") && [[ $old_cmd != *ichor/statusline.sh* ]]; then
  say "your old status line command was: $old_cmd (it stays in the backup)"
fi
new=$(jq -s '.[0] * .[1]' <(printf '%s' "$old") <(printf '%s' "$add"))
write_settings "$new"

cat <<EOF

Done. In Claude Code:
  - the theme is picked as "custom:ichor"; /theme lists it as Ichor.
  - if $dir/themes did not exist before, restart Claude Code once so it starts watching that folder.
  - the status line glyphs need a Nerd Font in your terminal (Ichor uses MonaspiceNe Nerd Font).
To undo: ./install.sh --uninstall, or restore the settings.json backup.
EOF
