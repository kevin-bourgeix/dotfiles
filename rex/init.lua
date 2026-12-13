local home = os.getenv("HOME")

-- Persistence is built into Rex 1.0+: sessions/tabs/panes come back after a server restart and Claude panes
-- resume their conversation (built-in `claude` resume rule, see `rex config check`). Nothing to configure.

-- herdr-style leader (ctrl+b): one-shot "leader" mode + floating which-key panel.
local function close_hint() end

-- { key, label, action, args }
local keys = {
  { "c", "new tab", "client.tab.new" },
  { "n", "next tab", "client.tab.next" },
  { "p", "prev tab", "client.tab.previous" },
  { "shift+x", "close tab", "client.tab.close" },
  { "shift+t", "rename tab", "client.tab.rename" },
  { "h", "focus left", "pane.focus.left" },
  { "j", "focus down", "pane.focus.down" },
  { "k", "focus up", "pane.focus.up" },
  { "l", "focus right", "pane.focus.right" },
  { "v", "split right", "pane.split.right" },
  { "-", "split down", "pane.split.down" },
  { "x", "close pane", "pane.close" },
  { "z", "zoom", "pane.zoom" },
  { "tab", "next pane", "pane.focus_next" },
  { "r", "resize mode", "client.mode.enter", { name = "resize" } },
  { "w", "switch session", "leader_sessions" },
  { "shift+n", "new session", "session.new" },
  { "shift+w", "rename session", "session.rename" },
  { "b", "sidebar", "client.sidebar.toggle" },
  { "s", "palette", "client.palette.toggle" },
  { "shift+r", "reload config", "client.config.reload" },
  { "ctrl+b", "send ctrl+b", "pane.send_key", { key = "ctrl+b" } },
  { "g", "lazygit", "leader_lazygit" },
  { "t", "worktrees", "leader_worktree" },
  { "shift+s", "ssh hosts", "leader_ssh" },
}
for i = 1, 9 do keys[#keys + 1] = { tostring(i), "tab " .. i, "client.tab.goto", { index = i } } end


-- Live cwd of a pane. The terminal "pwd" method is empty unless the shell emits OSC 7 (ours doesn't),
-- so read the foreground process cwd from the OS; fall back to pwd (OSC 7 URL, percent-encoded), then $HOME.
local function block_cwd(block_id)
  local ok, res = pcall(rex.block.call, "com.superlogical.terminal", "process", { block_id = block_id })
  local cwd = ok and res and res.foreground and res.foreground.cwd
  if not cwd then
    ok, res = pcall(rex.block.call, "com.superlogical.terminal", "pwd", { block_id = block_id })
    cwd = ok and res and res.pwd and res.pwd:match("^file://[^/]*(/.*)$")
    cwd = cwd and cwd:gsub("%%(%x%x)", function(h) return string.char(tonumber(h, 16)) end)
  end
  return cwd or home
end

-- host -> level ("prod" | "staging" | "dev") from ~/.ssh/config.d/hosts, where a `# level: X` line sits right
-- above its `Host name` line (same file and tags as tmux/ssh.sh).
local function ssh_levels()
  local levels, pending = {}, nil
  local f = io.open(home .. "/.ssh/config.d/hosts")
  if not f then return levels end
  for line in f:lines() do
    local lvl = line:match("^%s*#%s*level:%s*(%S+)")
    local host = line:match("^%s*[Hh]ost%s+(%S+)")
    if lvl then pending = lvl
    elseif host then
      if pending then levels[host] = pending end
      pending = nil
    elseif not line:match("^%s*$") then pending = nil end
  end
  f:close()
  return levels
end

-- { name, level, target = user@host:port } for each Host in ~/.ssh/config.d/hosts (same parse as tmux/ssh.sh)
local function ssh_hosts()
  local hosts, cur, pending = {}, nil, nil
  local f = io.open(home .. "/.ssh/config.d/hosts")
  if not f then return hosts end
  local function flush()
    if not cur then return end
    cur.target = (cur.user and cur.user .. "@" or "") .. (cur.hostname or cur.name) ..
      ((cur.port and cur.port ~= "22") and (":" .. cur.port) or "")
    hosts[#hosts + 1] = cur
    cur = nil
  end
  for line in f:lines() do
    local lvl = line:match("^%s*#%s*level:%s*(%S+)")
    local key, val = line:match("^%s*(%S+)%s+(%S+)")
    key = key and key:lower()
    if lvl then flush(); pending = lvl
    elseif key == "host" then flush(); cur = { name = val, level = pending or "-" }; pending = nil
    elseif cur and key == "hostname" then cur.hostname = val
    elseif cur and key == "user" then cur.user = val
    elseif cur and key == "port" then cur.port = val end
  end
  flush()
  f:close()
  return hosts
end

local function wrap(name, label, action, args)
  rex.action{
    name = name, title = label,
    run = function()
      close_hint()
      rex.client.queue(action, args)
    end,
  }
end
for i, k in ipairs(keys) do
  if k[3] == "leader_lazygit" then
    rex.action{
      name = "leader_lazygit", title = "lazygit",
      run = function(ctx)
        close_hint()
        -- ask the focused pane (ctx.block_id) explicitly; the default target isn't reliably the focused one
        local cwd = block_cwd(ctx.block_id)
        rex.session.new_layer{
          bounds = { 0.05, 0.05, 0.9, 0.9 }, focus = true,
          layout = rex.layout.block{
            flavor = "com.superlogical.terminal.shell",
            options = { command = { "/opt/homebrew/bin/lazygit" }, cwd = cwd, shell = "none" },
          },
        }
      end,
    }
    rex.bind("ctrl+b>g", "leader_lazygit")
  elseif k[3] == "leader_worktree" then
    rex.action{
      name = "leader_worktree", title = "worktrees",
      run = function(ctx)
        close_hint()
        local cwd = block_cwd(ctx.block_id)
        rex.session.new_layer{
          bounds = { 0.2, 0.15, 0.6, 0.7 }, focus = true,
          layout = rex.layout.block{
            flavor = "com.superlogical.terminal.shell",
            options = { command = { "/bin/bash", home .. "/.config/rex/wt.sh" }, cwd = cwd, shell = "none" },
          },
        }
      end,
    }
    rex.bind("ctrl+b>t", "leader_worktree")
  elseif k[3] == "leader_sessions" then
    rex.action{
      name = "leader_sessions", title = "switch session",
      run = function(ctx)
        close_hint()
        local current = ctx and ctx.session_id
        if not current then
          local sid = rex.session_id
          current = type(sid) == "function" and sid() or sid
        end
        local items, by_id, labels = {}, {}, {}
        local levels = ssh_levels()
        for _, s in ipairs(rex.call("session.list").sessions or {}) do
          labels[s.label or ""] = s.session_id
          if s.session_id ~= current then
            local host = (s.label or ""):match("^ssh%-(.+)$")
            local lvl = host and (levels[host] or "ssh")
            items[#items + 1] = { id = s.session_id, title = s.label or s.session_id,
              icon = host and "server" or "terminal", detail = lvl }
            by_id[s.session_id] = { session = s.session_id }
          end
        end
        -- zoxide dirs (like sessionx's zoxide mode); a dir whose basename is already a session label is skipped
        local r = rex.exec({ "/opt/homebrew/bin/zoxide", "query", "-l" })
        if r and r.ok then
          for dir in r.stdout:gmatch("[^\n]+") do
            local name = dir:match("([^/]+)/?$") or dir
            if not labels[name] and #items < 200 then
              items[#items + 1] = { id = "dir:" .. dir, title = name, subtitle = dir:gsub("^" .. home, "~"), icon = "folder" }
              by_id["dir:" .. dir] = { dir = dir, label = name }
            end
          end
        end
        if #items == 0 then return end
        local pick = rex.ui.pick{ title = "Switch session", confirm = "Open", items = items }
        if type(pick) == "table" then pick = pick.id or pick[1] or (pick.ids and pick.ids[1]) end
        local sel = pick and by_id[pick]
        if not sel then return end
        local sid = sel.session
        if not sid then
          local res = rex.call("session.create", {
            label = sel.label,
            initial_windows = { { layout = { block = { flavor = "com.superlogical.terminal.shell", options = { cwd = sel.dir } } } } },
          })
          sid = res and res.session_id
        end
        if sid then rex.client.queue("session.select", { session_id = sid }) end
      end,
    }
    rex.bind("ctrl+b>w", "leader_sessions")
  elseif k[3] == "leader_ssh" then
    -- ssh host picker (port of tmux/ssh.sh): hosts from ~/.ssh/config.d/hosts; a host opens in its own session
    -- `ssh-<name>`, picking it again opens another tab (= connection) there. prod/staging: `ssh.sh connect` tints the
    -- pane background (OSC 11, tmux colours) and the tab name gets [PROD]/[STAGING]. add = tmux/ssh.sh's prompt in a float, edit/delete = $EDITOR.
    local ssh_sh = home .. "/.config/tmux/ssh.sh"
    local function float(cmd, bounds)
      rex.session.new_layer{
        bounds = bounds or { 0.2, 0.15, 0.6, 0.7 }, focus = true,
        layout = rex.layout.block{ flavor = "com.superlogical.terminal.shell", options = { command = cmd, shell = "none" } },
      }
    end
    rex.action{
      name = "leader_ssh", title = "ssh hosts",
      run = function()
        close_hint()
        local items, by_id = {}, {}
        for _, h in ipairs(ssh_hosts()) do
          items[#items + 1] = { id = "host:" .. h.name, title = h.name, subtitle = h.target, icon = "server", detail = h.level }
          by_id["host:" .. h.name] = h
        end
        items[#items + 1] = { id = "add", title = "add host", icon = "plus" }
        items[#items + 1] = { id = "edit", title = "edit / delete hosts", icon = "gear" }
        local pick = rex.ui.pick{ title = "SSH hosts", confirm = "Connect", items = items }
        if type(pick) == "table" then pick = pick.id or pick[1] or (pick.ids and pick.ids[1]) end
        if pick == "add" then return float({ "/bin/bash", ssh_sh, "add" }, { 0.25, 0.25, 0.5, 0.4 }) end
        if pick == "edit" then
          return float({ "/bin/zsh", "-lc", "${EDITOR:-nvim} ~/.ssh/config.d/hosts" })
        end
        local h = pick and by_id[pick]
        if not h then return end
        local label = "ssh-" .. h.name:gsub("[.:]", "-")
        local tab = (h.level == "prod" or h.level == "staging") and (h.name .. " [" .. h.level:upper() .. "]") or h.name
        local layout = { block = { flavor = "com.superlogical.terminal.shell",
          options = { command = { "/bin/bash", ssh_sh, "connect", h.name }, shell = "none" } } }
        local sid
        for _, s in ipairs(rex.call("session.list").sessions or {}) do
          if s.label == label then sid = s.session_id end
        end
        if sid then
          rex.call("session.new_window", { session_id = sid, window_label = tab, layout = layout })
        else
          local res = rex.call("session.create", { label = label, initial_windows = { { window_label = tab, layout = layout } } })
          sid = res and res.session_id
        end
        if sid then rex.client.queue("session.select", { session_id = sid }) end
      end,
    }
    rex.bind("ctrl+b>shift+s", "leader_ssh")
  else
    local n = "leader_k" .. i
    wrap(n, k[2], k[3], k[4])
    rex.bind("ctrl+b>" .. k[1], n)
  end
end

-- Theme: soviet-dark, the same Ghostty theme file as ghostty/tmux/starship. Rex keeps themes in the app (macOS
-- defaults), not in this file, so this palette action imports + selects it once per machine. An untracked
-- ~/.config/local-theme/rex-theme (Ghostty theme format) wins, like the other local colour overrides (README).
rex.action{
  name = "theme_soviet", title = "Import + use soviet-dark theme",
  run = function()
    local file = home .. "/.config/local-theme/rex-theme"
    local f = io.open(file)
    if f then f:close() else file = home .. "/.config/ghostty/themes/soviet-dark" end
    rex.client.queue("client.theme.import", { path = file })
    rex.client.queue("client.theme.change", { name = file:match("([^/]+)$") })
  end,
}

-- resize mode (entered via leader+r)
rex.mode("resize", { exclusive = true })
for key, dir in pairs{ left = "left", h = "left", right = "right", l = "right", up = "up", k = "up", down = "down", j = "down" } do
  rex.bind("resize/" .. key, "pane.resize", { direction = dir })
end

-- leader+? : black cheat-sheet panel, any key closes it
do
  local q, seen = {}, false
  for _, k in ipairs(keys) do
    if not k[1]:match("^%d$") or (k[1] == "1" and not seen) then
      if k[1] == "1" then seen = true end
      q[#q + 1] = "'" .. string.format("%-9s %s", k[1] == "1" and "1-9" or k[1], k[1] == "1" and "go to tab" or k[2]) .. "'"
    end
  end
  local cmd = "printf '%s\\n' " .. table.concat(q, " ") .. "; exec /bin/bash -c 'read -rsn1'"
  rex.action{
    name = "leader_help", title = "keys",
    run = function()
      rex.session.new_layer{
        bounds = { 0.62, 0.05, 0.36, 0.9 }, focus = true,
        layout = rex.layout.block{
          flavor = "com.superlogical.terminal.shell",
          options = { command = { "sh", "-c", cmd }, shell = "none" },
        },
      }
    end,
  }
  rex.bind("ctrl+b>shift+/", "leader_help")
  rex.bind("ctrl+b>shift+,", "leader_help")
end
