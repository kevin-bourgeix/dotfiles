#!/bin/bash
# SSH host picker for tmux (prefix S, in a popup). Hosts live in ~/.ssh/config.d/hosts (outside this repo),
# each block optionally tagged with a `# level: prod|staging|dev` line right above `Host`.
# enter: open host in its own session `ssh-<name>` (again = new window there) | ctrl-a add | ctrl-e edit | ctrl-x delete
# Inside an ssh-<name> session every new window/split is another connection to that host; prod/staging tint the bg.
# @ssh_level / @ssh_target on the session drive the 󰣀 marker in the sessionx list (sessionx-list.sh).
# `ssh.sh add` runs only the add prompt (rex picker, rex/init.lua). `ssh.sh connect <name>` is the pane command (pauses on connection errors so the window doesn't just vanish).
export PATH="/opt/homebrew/bin:$PATH"
SELF="$(cd "$(dirname "$0")" && pwd)/$(basename "$0")"
DIR="$HOME/.ssh/config.d"
HOSTS="$DIR/hosts"
CFG="$HOME/.ssh/config"

if [ "$1" = connect ]; then
  # Outside tmux (Rex), tint prod/staging with OSC 11 (pane background, same colours as the tmux window-style
  # below); tmux does it with window-style instead. OSC 111 restores the theme background on exit.
  if [ -z "$TMUX" ]; then
    lvl=$(awk -v n="$2" '/^[[:space:]]*#[[:space:]]*level:/ { sub(/.*level:[[:space:]]*/, ""); p = $1; next }
      tolower($1) == "host" { if ($2 == n) { print p; exit } p = "" }' "$HOSTS" 2>/dev/null)
    case "$lvl" in prod) bg="#3a1a1a" ;; staging) bg="#3a2f1a" ;; *) bg="" ;; esac
    [ -n "$bg" ] && { printf '\033]11;%s\007' "$bg"; trap 'printf "\033]111\007"' EXIT; }
  fi
  ssh "$2"; rc=$?
  [ $rc -eq 255 ] && { echo; read -rsn1 -p "ssh $2 failed (255), press a key"; }
  exit 0
fi

# --- bootstrap (idempotent) ---
mkdir -p "$DIR" && chmod 700 "$HOME/.ssh" "$DIR"
[ -f "$HOSTS" ] || { touch "$HOSTS"; chmod 600 "$HOSTS"; }
if [ ! -f "$CFG" ]; then
  printf 'Include config.d/hosts\n' >"$CFG"; chmod 600 "$CFG"
elif ! awk 'tolower($1) ~ /^(host|match)$/ { exit } tolower($1) == "include" && $2 ~ /config\.d\/(hosts|\*)$/ { ok = 1; exit } END { exit !ok }' "$CFG"; then
  # Include missing, or below a Host/Match line (then it's scoped to that block and silently ignored
  # for our hosts, e.g. when a tool prepends its own Host block): (re)place it at the very top.
  [ -f "$CFG.bak" ] || cp -p "$CFG" "$CFG.bak"
  { printf 'Include config.d/hosts\n\n'; grep -vE '^[[:space:]]*Include[[:space:]]+config\.d/hosts[[:space:]]*$' "$CFG"; } >"$CFG.tmp" \
    && cat "$CFG.tmp" >"$CFG" && rm -f "$CFG.tmp"
fi

# level -> "window bg|status bg"
colours() { case "$1" in prod) echo "#3a1a1a|#6b2626" ;; staging) echo "#3a2f1a|#5c4420" ;; *) echo "" ;; esac; }

# raw records: name \t level \t user@host:port
records() {
  awk '
    function flush() { if (name != "") printf "%s\t%s\t%s%s%s\n", name, (lvl == "" ? "-" : lvl), (user == "" ? "" : user "@"), (hn == "" ? name : hn), (port == "" || port == 22 ? "" : ":" port) }
    /^[[:space:]]*#[[:space:]]*level:/ { flush(); name = ""; sub(/.*level:[[:space:]]*/, ""); pend = $1; next }
    tolower($1) == "host" { flush(); name = $2; lvl = pend; pend = ""; user = hn = port = ""; next }
    tolower($1) == "hostname" { hn = $2 } tolower($1) == "user" { user = $2 } tolower($1) == "port" { port = $2 }
    END { flush() }' "$HOSTS"
}

# fzf lines: name \t pretty (name padded, coloured level, target)
pretty() {
  records | awk -F'\t' '{
    c = ($2 == "prod") ? "\033[1;31m" : ($2 == "staging") ? "\033[33m" : "\033[2m"
    printf "%s\t%-24s %s%-8s\033[0m %s\n", $1, $1, c, $2, $3 }'
}

level_of() { records | awk -F'\t' -v n="$1" '$1 == n { print $2 }'; }
target_of() { records | awk -F'\t' -v n="$1" '$1 == n { print $3 }'; }

open() {  # $1 host name
  local name=$1 s="ssh-${1//[.:]/-}" lvl c win st
  lvl=$(level_of "$name"); c=$(colours "$lvl"); win=${c%|*}; st=${c#*|}
  local cmd="bash '$SELF' connect '$name'"
  if tmux has-session -t "=$s" 2>/dev/null; then
    tmux new-window -t "$s:" -n "$name"
  else
    tmux new-session -d -s "$s" -n "$name" "$cmd"
    tmux set -t "$s" default-command "$cmd"
    tmux set -t "$s" @ssh_level "$lvl"
    tmux set -t "$s" @ssh_target "$(target_of "$name")"
    if [ -n "$c" ]; then
      tmux set -t "$s" status-style "bg=$st,fg=#e9dfd0"
      tmux set-hook -t "$s" after-new-window "set -w window-style 'bg=$win' ; set -w window-active-style 'bg=$win' ; rename-window '$name'"
      tmux set -w -t "$s:" window-style "bg=$win"
      tmux set -w -t "$s:" window-active-style "bg=$win"
    else
      tmux set-hook -t "$s" after-new-window "rename-window '$name'"
    fi
  fi
  tmux switch-client -t "=$s"
}

add() {
  local name target port lvl user hn
  read -rp "name (alias): " name; [ -z "$name" ] && return
  [[ "$name" =~ ^[A-Za-z0-9_-]+$ ]] || { read -rsn1 -p "name: letters, digits, - and _ only"; return; }
  [ -n "$(level_of "$name")" ] && { read -rsn1 -p "$name already exists"; return; }
  read -rp "user@ip: " target; [ -z "$target" ] && return
  read -rp "port [22]: " port
  lvl=$(printf 'prod\nstaging\ndev\n' | fzf --prompt="level> " --height=6 --no-info --reverse) || return
  if [[ "$target" == *@* ]]; then user=${target%@*}; hn=${target#*@}; else hn=$target; fi
  {
    [ -s "$HOSTS" ] && echo
    echo "# level: $lvl"
    echo "Host $name"
    echo "  HostName $hn"
    [ -n "$user" ] && echo "  User $user"
    [ -n "$port" ] && [ "$port" != 22 ] && echo "  Port $port"
  } >>"$HOSTS"
}

delete() {  # drops the `# level:` line + Host block + trailing blank lines
  local name=$1 ans
  [ -z "$name" ] && return
  read -rsn1 -p "delete $name? [y/N] " ans; echo
  [ "$ans" = y ] || return
  awk -v n="$name" '
    /^[[:space:]]*#[[:space:]]*level:/ { if (pend != "") print pend; pend = $0; skip = 0; next }
    tolower($1) == "host" { if ($2 == n) { skip = 1; pend = ""; next } if (pend != "") print pend; pend = ""; skip = 0 }
    { if (pend != "") { print pend; pend = "" } if (!skip) print }
    END { if (pend != "") print pend }' "$HOSTS" | cat -s >"$HOSTS.tmp" && cat "$HOSTS.tmp" >"$HOSTS" && rm -f "$HOSTS.tmp"
}

# `ssh.sh add`: just the add prompt (used by the rex ssh picker, rex/init.lua leader_ssh)
[ "$1" = add ] && { add; exit 0; }

while :; do
  lines=$(pretty)
  header="enter connect | ctrl-a add | ctrl-e edit | ctrl-x delete"
  [ -z "$lines" ] && header="no hosts yet: ctrl-a to add"
  out=$(printf '%s' "$lines" | fzf --ansi --reverse --prompt="ssh> " --header="$header" \
    --delimiter=$'\t' --with-nth=2.. \
    --bind 'enter:become(echo CONNECT {1})' \
    --bind 'ctrl-a:become(echo ADD)' \
    --bind 'ctrl-e:become(echo EDIT)' \
    --bind 'ctrl-x:become(echo DEL {1})') || exit 0
  act=${out%% *}; arg=${out#* }; [ "$arg" = "$out" ] && arg=""
  case "$act" in
    CONNECT) [ -n "$arg" ] && { open "$arg"; exit 0; } ;;
    ADD) add ;;
    EDIT) ${EDITOR:-nvim} "$HOSTS" ;;
    DEL) delete "$arg" ;;
    *) exit 0 ;;
  esac
done
