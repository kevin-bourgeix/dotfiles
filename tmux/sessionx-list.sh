#!/bin/bash
# Session list for tmux-sessionx (loaded via fzf `start:reload`, see tmux.conf), same order as the plugin's
# get_sorted_sessions. ssh sessions (ssh.sh) get `  󰣀 <level> <target>` appended; the plugin strips everything
# after 2+ spaces (strip_git_branch_info) before switching/previewing, so the marker is display only.
export PATH="/opt/homebrew/bin:$PATH"
current=$(tmux display-message -p '#S')
last=$(tmux display-message -p '#{client_last_session}')

# name \t level \t target  (level "" = local session)
rows=$(tmux list-sessions -F $'#{session_name}\t#{@ssh_level}\t#{@ssh_target}' | awk -F'\t' -v cur="$current" -v last="$last" '
  $1 == cur { next }
  { if ($2 == "" && $1 ~ /^ssh-/) $2 = "-"; line = $1 "\t" $2 "\t" $3 }
  $1 == last { tail = line; next }
  { print line }
  END { if (tail != "") print tail }')
[ -z "$rows" ] && rows=$(tmux list-sessions -F $'#{session_name}\t#{@ssh_level}\t#{@ssh_target}' | head -1)

printf '%s\n' "$rows" | awk -F'\t' '
  { n[NR] = $1; l[NR] = $2; t[NR] = $3; if (length($1) > w) w = length($1) }
  END {
    for (i = 1; i <= NR; i++) {
      if (l[i] == "") { print n[i]; continue }
      c = (l[i] == "prod") ? "\033[1;31m" : (l[i] == "staging") ? "\033[33m" : "\033[2m"
      lvl = (l[i] == "-") ? "ssh" : l[i]
      printf "%-" w "s  %s󰣀 %s\033[0m%s\n", n[i], c, lvl, (t[i] == "" ? "" : " \033[2m" t[i] "\033[0m")
    }
  }'
