#!/bin/bash
# tmux-resurrect post-save hook: rewrite each claude pane's saved command to `claude --resume <sessionId>`
# so the restore resumes that pane's own conversation (same lookup as rex/persist.lua).
# Save file: tab-separated; pane lines are
#   pane session window_index window_active :window_flags pane_index pane_title :cwd pane_active cmd :full_command
export PATH="/opt/homebrew/bin:$PATH"
dir=$(tmux show -gqv @resurrect-dir); dir=${dir/#\~/$HOME}; dir=${dir:-$HOME/.local/share/tmux/resurrect}
file=$(readlink -f "$dir/last" 2>/dev/null) && [ -f "$file" ] || exit 0

procs=$(ps -A -o pid=,ppid=,comm=)
claude_under() {  # first descendant of $1 whose command is claude (breadth-first)
  local q=("$1") p pid ppid comm
  while [ ${#q[@]} -gt 0 ]; do
    p=${q[0]}; q=("${q[@]:1}")
    while read -r pid ppid comm; do
      [ "$ppid" = "$p" ] || continue
      [ "${comm##*/}" = claude ] && { echo "$pid"; return; }
      q+=("$pid")
    done <<<"$procs"
  done
}

# "session<TAB>window<TAB>pane<TAB>sessionId" for every live pane running claude
map=$(tmux list-panes -a -F "#{session_name}	#{window_index}	#{pane_index}	#{pane_pid}" |
  while IFS=$'\t' read -r s w p pid; do
    c=$(claude_under "$pid"); [ -n "$c" ] || continue
    id=$(jq -r '.sessionId // empty' "$HOME/.claude/sessions/$c.json" 2>/dev/null)
    [ -n "$id" ] && printf '%s\t%s\t%s\t%s\n' "$s" "$w" "$p" "$id"
  done)
[ -n "$map" ] || exit 0

tmp=$(mktemp) || exit 1
awk -F'\t' -v OFS='\t' '
  NR == FNR { id[$1 FS $2 FS $3] = $4; next }
  $1 == "pane" && (($2 FS $3 FS $6) in id) { $NF = ":claude --resume " id[$2 FS $3 FS $6] }
  { print }
' <(printf '%s\n' "$map") "$file" >"$tmp" && cat "$tmp" >"$file"
rm -f "$tmp"
