# ~/.config

Personal config: zsh, nvim, ghostty + tmux, rex, zed, claude.

## New machine

Prerequisites: [Homebrew](https://brew.sh) and `xcode-select --install`.

```sh
git clone <repo-url> ~/.config
~/.config/install.sh    # run in your own terminal: casks may prompt for a password
```

`install.sh` is idempotent. It runs brew bundle, links `claude/*` into `~/.claude`, adds the zsh stubs,
installs the tmux plugins (TPM), sets the rust toolchain, installs nvm + LTS node, and shows hidden files in Finder.
If a package fails it still does the rest, then exits 1.

Then, by hand:

1. Open a new shell.
2. Set a git identity: `git config --global user.name` and `user.email`.
3. Check GitHub access: `ssh -T git@github.com`.
4. Sign in to the App Store, then re-run `install.sh` if RunCat Neo failed.
5. Run `nvim`: plugins clone and Mason installs servers. Restart it when done.
6. Run `claude` and sign in.
7. Grant the app permissions below, and open the other menu bar apps and Logi Options+ once.
8. Free Ctrl-Space for nvim completion: System Settings → Keyboard → Keyboard Shortcuts → Input Sources,
   untick "Select the previous input source". macOS swallows the key otherwise, even with a single layout.

Optional, not done by `install.sh`:

- Rex: no Homebrew cask, install it separately. `rex/` is ready for it.
- Screenshots saved to a file and copied to the clipboard: `nvim/shot2clip-setup.md`.

Claude Code: `install.sh` symlinks `claude/` (settings, CLAUDE.md, RTK.md, statusline) into `~/.claude`;
an existing real file there is moved to `*.bak`. Not tracked: plugins, skills (symlinks to local repos), history.

Rex font is an app setting, not in the repo: pick "GeistMono Nerd Font" in Rex's terminal font picker.

Loop: grant Accessibility once, same place; prefs also untracked.

`~/.zshrc` and `~/.zshenv` are stubs that source the repo versions. Tool installers (conda, bun, sdkman…)
append their init blocks to `~/.zshrc`. That is the stub, not the repo, on purpose: machine-specific stuff
stays out of git. nvm is the exception: `install.sh` keeps it out of the stub because `zshrc` lazy-loads it.

## Contents

- `starship.toml` prompt
- `zsh/` shell config (zshenv = env vars, zshrc = interactive; Ctrl-R = fzf history, `cd` = zoxide)
- `nvim/` see `nvim/README.md`
- `ghostty/` terminal: GeistMono + soviet-dark theme (same palette as nvim); every window attaches tmux session `main`
- `tmux/` see below
- `rex/`, `zed/` app configs
- `claude/` Claude Code config, linked into `~/.claude` by `install.sh`
- `install.sh` new-machine bootstrap
- `Brewfile` packages the configs above need; extend with `brew bundle dump --no-vscode`

## Rex

`rex/init.lua`, same keys as tmux below. Leader `ctrl+b` (which-key panel = Rex setting "Show key sequence hints", palette "Turn on which-key"; `ctrl+b ?` lists the keys): `c n p X T` tabs, `1-9` go to tab,
`h j k l v - x z Tab` panes, `r` resize mode, `w` sessions, `N W` new/rename session, `g` lazygit, `t` worktrees,
`S` ssh hosts, `b` sidebar, `s` palette, `R` reload. Rex doesn't watch the file: `ctrl+b R` or `rex config reload`.

| tmux | Rex |
|---|---|
| `w` sessionx (fzf + zoxide) | `leader_sessions`: native picker of the other sessions (ssh ones show their level) + zoxide dirs; a dir opens as a session named after it |
| `S` ssh picker (`tmux/ssh.sh`) | `leader_ssh`: same hosts file and `# level:` tags; a host opens in session `ssh-<name>`, picking it again opens another tab there. prod/staging panes get the same dark red/amber background as in tmux (`ssh.sh connect` sets it with OSC 11) and the tab is named `name [PROD]`. `add host` runs `ssh.sh add`, `edit / delete` opens `$EDITOR` |
| `g` / `t` popups | floating layers in the focused pane's cwd (`t` = `rex/wt.sh`) |
| resurrect + continuum + `resurrect-claude.sh` | built into Rex 1.0+: layout, cwd, and Claude panes come back as `claude --resume <id>` (built-in resume rule) |
| status bar / soviet-dark | Rex has a sidebar, no status line. Theme lives in the app: run "Import + use soviet-dark theme" from the palette once per machine |
| copy mode | built in: `⇧⌘C`, vi keys |

The app needs Remote Control (Settings > General) only for `rex -C … do` from a shell; the keys above work without it.
Community plugins and configs: https://github.com/beejmaxx/awesome-rex.

## tmux

Stands in for Rex. Leader is `ctrl+b`, with the same keys as `rex/init.lua`: `c n p X T` windows, `h j k l v - x z Tab` panes,
`r` resize mode, `w` sessions (sessionx), `N W s` new/rename/tree, `g` lazygit, `t` worktrees, `S` ssh hosts, `b` status bar, `R` reload.
`ctrl+b` pops up a menu of these keys right away (native `display-menu`, "LEADER MENU" in `tmux.conf`); the next key runs
the action, so typing `ctrl+b v` fast still just splits. In a terminal too short for the menu, `ctrl+b` acts as a plain prefix.

Plugins (TPM, in `~/.local/share/tmux/plugins`): resurrect, continuum, sessionx. `ctrl+b P` has install/update/save/restore.
Persistence: continuum saves every 5 min (`ctrl+b P s` saves now) and restores when the tmux server starts, i.e. the
first Ghostty window after a reboot. Claude panes come back as `claude --resume <id>` (`tmux/resurrect-claude.sh`), nvim and lazygit are relaunched.

On a machine where Ghostty was installed by hand: `brew install --cask --adopt ghostty` once.

## Local colour override

Colours can be overridden per machine without committing them: put files in `~/.config/local-theme/`
(untracked, `.gitignore`'s `*` keeps it out). Each one is optional; without it the tool keeps soviet-dark.

- `rex-theme`: a Ghostty-format theme file, imported instead of soviet-dark by the Rex palette action "Import + use soviet-dark theme".
- `ghostty.conf`: ghostty keys (`palette`, `background`, `foreground`, `cursor-color`, `selection-*`), loaded after `ghostty/config.ghostty`.
- `tmux.conf`: sourced after the theme block in `tmux/tmux.conf`; re-set the `*-style` / `*-format` options to change.
- `starship-palette.toml`: a `[palettes.local]` table with the same `color_*` keys as `starship.toml`. `zshenv` builds
  `local-theme/starship.toml` from both (rebuilt when either changes) and points `STARSHIP_CONFIG` at it.
- `nvim.lua`: returns `{ colorscheme = "...", apply = fn, modes = {...}, statusline = {...} }`. `colorscheme` replaces soviet-dark
  as the base (e.g. `soviet-light`); `apply()` sets highlights after the colorscheme
  (and on every `ColorScheme`); `modes` (`n i v V c R s S t no`) and `statusline` (`mode_fg file git octo grapple tasks diag pos short`)
  recolour galaxyline.
