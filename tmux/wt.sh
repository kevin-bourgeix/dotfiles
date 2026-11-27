#!/bin/bash
# Worktree picker for tmux (prefix t, in a popup). Port of rex/wt.sh. Runs in the focused pane's cwd.
# enter: open/switch session | ctrl-d: remove worktree + session | "+ new": create from branch name
export PATH="/opt/homebrew/bin:$PATH"
ROOT="$HOME/Repos/worktrees"
common=$(git rev-parse --path-format=absolute --git-common-dir 2>/dev/null) || { echo "not in a git repo"; read -rsn1; exit 1; }
main=$(dirname "$common")
repo=$(basename "$main")

list() { git -C "$main" worktree list --porcelain | awk '/^worktree /{p=$2} /^branch /{sub("refs/heads/","",$2); print $2 "\t" p}'; }
label() { local s="$repo/$1"; echo "${s//[.:]/-}"; }  # tmux session names can't hold . or :
open() {  # $1 branch, $2 path
  local s; s=$(label "$1")
  tmux has-session -t "=$s" 2>/dev/null || tmux new-session -d -s "$s" -c "$2"
  tmux switch-client -t "=$s"
}

sel=$( { echo "+ new"; list; } | fzf --prompt="$repo worktree> " --header="enter open | ctrl-d remove" \
  --expect=ctrl-d --delimiter=$'\t' --with-nth=1 ) || exit 0
key=$(sed -n 1p <<<"$sel"); line=$(sed -n 2p <<<"$sel")
[ -z "$line" ] && exit 0

if [ "$line" = "+ new" ]; then
  read -rp "branch: " br; [ -z "$br" ] && exit 0
  path="$ROOT/$repo-${br//\//-}"
  mkdir -p "$ROOT"
  git -C "$main" worktree add "$path" -b "$br" 2>/dev/null || git -C "$main" worktree add "$path" "$br" || { read -rsn1; exit 1; }
  open "$br" "$path"
else
  br=${line%%$'\t'*}; path=${line#*$'\t'}
  if [ "$key" = ctrl-d ]; then
    [ "$path" = "$main" ] && { echo "refusing to remove main worktree"; read -rsn1; exit 1; }
    s=$(label "$br")
    [ "$(tmux display -p '#S')" = "$s" ] && { echo "you're in that session: switch away first"; read -rsn1; exit 1; }
    tmux kill-session -t "=$s" 2>/dev/null
    git -C "$main" worktree remove "$path" || { read -rsn1; exit 1; }
  else
    open "$br" "$path"
  fi
fi
