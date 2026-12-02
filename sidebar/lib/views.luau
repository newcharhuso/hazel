--!nonstrict
-- Menu contents. Each view: size, optional load(c), draw(c) -> title, toggle, rows, gear command.
return function(c) -- c: data, label, entry, sh, act, quote, render, dismiss
  local label, entry, sh, quote = c.label, c.entry, c.sh, c.quote
  local V = {}
  local system = require("./system.luau")
  local home = noctalia.getenv("HOME") or ""
  local plugin = home .. "/.local/share/noctalia/plugins/hazel-sidebar/"
  local function panelCmd(id) return "noctalia msg panel-toggle " .. id end
  local function center(tab) return "noctalia msg panel-open control-center " .. tab end
  local function run(cmd) sh(cmd) c.dismiss() end
  local function dim(key, text) return label(text, { key = key, fontSize = 11, color = "on_surface/0.8" }) end
  local function button(key, glyph, text, onClick, selected)
    return ui.button({ key = key, glyph = glyph, text = text, variant = if selected then "primary" else "ghost", controlSize = "sm", flexGrow = 1, onClick = onClick })
  end
  local function bytes(n)
    n = tonumber(n) or 0
    if n >= 1073741824 then return string.format("%.1f GB", n / 1073741824) end
    if n >= 1048576 then return string.format("%.1f MB", n / 1048576) end
    return string.format("%d KB", math.floor(n / 1024))
  end
  local function read(path) return noctalia.string.trim(noctalia.readFile(path) or "") end
  local clock = if system.hour24() then "%H:%M" else "%I:%M %p"

  ------------------------------------------------------------ calendar
  local month = 0
  V.calendar = { size = { 320, 372 }, reset = function() month = 0 end, draw = function()
    local now = os.date("*t")
    local first = os.time({ year = now.year, month = now.month + month, day = 1, hour = 12 })
    local f = os.date("*t", first)
    local days = os.date("*t", os.time({ year = f.year, month = f.month + 1, day = 0, hour = 12 })).day
    local lead = (f.wday + 5) % 7 -- Monday first
    local function cell(key, text, color, fill)
      return ui.column({ key = key, width = 36, height = 30, radius = 8, fill = fill or "on_surface/0", align = "center", justify = "center" },
        { label(text, { fontSize = 12, color = color }) })
    end
    local rows = {
      ui.row({ key = "nav", align = "center", gap = 4 }, {
        label(os.date("%B %Y", first), { fontSize = 13, flexGrow = 1 }),
        ui.button({ glyph = "chevron-left", variant = "ghost", controlSize = "sm", onClick = function() month -= 1 c.render() end }),
        ui.button({ glyph = "chevron-right", variant = "ghost", controlSize = "sm", onClick = function() month += 1 c.render() end }),
      }),
    }
    local names = {}
    for i = 1, 7 do
      -- 1 January 2024 was a Monday; the names come from the system locale.
      local name = system.short(os.date("%a", os.time({ year = 2024, month = 1, day = i, hour = 12 })), 2)
      table.insert(names, cell("n" .. i, name, "on_surface/0.72"))
    end
    table.insert(rows, ui.row({ key = "names", justify = "space_between" }, names))
    for week = 0, 5 do
      local cells = {}
      for d = 1, 7 do
        local day = week * 7 + d - lead
        local today = month == 0 and day == now.day
        table.insert(cells, cell("d" .. d, if day >= 1 and day <= days then tostring(day) else "",
          "on_surface", if today then "on_surface/0.2" else nil))
      end
      table.insert(rows, ui.row({ key = "week" .. week, justify = "space_between" }, cells))
    end
    return os.date("%A %d %B"), nil, rows, center("calendar")
  end }

  ------------------------------------------------------------ notifications
  local runtime = noctalia.getenv("XDG_RUNTIME_DIR") or "/run/user/1000"
  local notes = runtime .. "/hazel-notifications.json"
  V.notifications = { size = { 340, 440 }, live = true, load = function()
    local d = c.data
    sh("noctalia msg notification-dnd-status", function(res)
      d.dnd = string.find(res.stdout or "", "on") ~= nil or string.find(res.stdout or "", "true") ~= nil
      -- Our own record (notes.py); looking at it marks everything as read.
      d.list = noctalia.json.decode(noctalia.readFile(notes) or "") or {}
      noctalia.writeFile(runtime .. "/hazel-notifications-seen", string.format("%.0f", noctalia.nowMs()))
      c.render()
    end)
  end, draw = function()
    local d, rows = c.data, {}
    for i, n in d.list or {} do
      if i > 30 then break end
      local body = string.gsub(string.gsub(n.body or "", "<[^>]*>", ""), "%s+", " ")
      table.insert(rows, ui.column({ key = "note" .. i .. "-" .. n.ms, gap = 2, padding = 8, radius = 10, fill = "on_surface/0.06",
        border = "on_surface/0.08", borderWidth = 1 }, {
        dim("a", (n.app or "") .. "  " .. os.date(clock, math.floor(n.ms / 1000))),
        label(n.summary or "", { key = "s", fontSize = 12, maxWidth = 280 }),
        ui.label({ key = "b", text = body, fontSize = 11, color = "on_surface/0.85", maxLines = 3, maxWidth = 280, visible = body ~= "" }),
      }))
    end
    if d.list and #rows == 0 then table.insert(rows, dim("none", "No notifications")) end
    table.insert(rows, 1, ui.row({ key = "tools", gap = 6 }, {
      button("dnd", if d.dnd then "bell-off" else "bell", if d.dnd then "Silenced" else "Silence",
        function() c.act("noctalia msg notification-dnd-toggle") end, d.dnd),
      button("clear", "trash", "Clear", function() c.act("noctalia msg notification-clear-history; rm -f \"" .. notes .. "\"; sleep 0.3") end),
    }))
    return "Notifications", nil, rows, center("notifications")
  end, height = function()
    local list = c.data.list
    if not list then return nil end
    local h = c.head + 34
    for i, n in list do
      if i > 30 then break end
      local body = #(n.body or "")
      h += 56 + math.min(math.ceil(body / 42), 3) * 15
    end
    return math.clamp(h + (if #list == 0 then 30 else 0), 160, 440)
  end }

  ------------------------------------------------------------ media
  V.media = { size = { 340, 275 }, live = true, load = function() c.render() end, height = function()
    local p = noctalia.mediaPlayer()
    return if not p then 130 elseif (p.lengthMs or 0) > 0 then 275 else 215
  end, draw = function()
    local p = noctalia.mediaPlayer()
    if not p then return "Media", nil, { dim("none", "Nothing is playing") }, center("media") end
    local m = noctalia.state.get("media")
    local function time(ms) local s = math.floor((ms or 0) / 1000) return string.format("%d:%02d", s // 60, s % 60) end
    local function media(verb) return function() c.act("noctalia msg media " .. verb) end end
    local rows = {
      ui.row({ key = "top", gap = 12, align = "center" }, {
        if m and m.art then ui.image({ key = "art", path = m.art, width = 64, height = 64, radius = 10, fit = "cover" })
          else ui.glyph({ key = "art", name = "music", size = 32, color = "on_surface" }),
        ui.column({ key = "txt", flexGrow = 1, gap = 3 }, {
          label(p.title, { fontSize = 13, maxWidth = 200 }),
          label(table.concat(p.artists, ", "), { fontSize = 11, color = "on_surface/0.8", maxWidth = 200 }),
          dim("who", p.identity or ""),
        }),
      }),
    }
    if (p.lengthMs or 0) > 0 then
      table.insert(rows, ui.slider({ key = "seek", min = 0, max = p.lengthMs // 1000, step = 1, value = p.positionMs // 1000,
        onChange = function(v) c.data.seek = tonumber(v) end,
        onDragEnd = function() if c.data.seek then sh("playerctl position " .. math.floor(c.data.seek)) end end }))
      table.insert(rows, ui.row({ key = "times", justify = "space_between" }, { dim("at", time(p.positionMs)), dim("len", time(p.lengthMs)) }))
    end
    table.insert(rows, ui.row({ key = "keys", gap = 8, justify = "center" }, {
      button("prev", "player-skip-back", nil, media("previous")),
      button("play", if p.status == "Playing" then "player-pause" else "player-play", nil, media("toggle")),
      button("next", "player-skip-forward", nil, media("next")),
    }))
    return "Media", nil, rows, center("media")
  end }

  ------------------------------------------------------------ tray
  local script = plugin .. "tray.py"
  local function trayRun(args)
    local argv = { "/usr/bin/python3", "-I", script }
    for _, a in args do table.insert(argv, a) end
    noctalia.runAsync(argv, function() end, 5000)
    c.dismiss()
  end
  V.tray = { size = { 300, 420 }, load = function(key)
    local d = c.data
    noctalia.runAsync({ "/usr/bin/python3", "-I", script, "menu", key }, function(res)
      d.entries = noctalia.json.decode(res.stdout or "") or {}
      c.render()
    end, 5000)
  end, height = function()
    if not c.data.entries then return nil end
    local h = 120
    for _, e in c.data.entries do h += if e.separator then 20 else 42 end
    return math.clamp(h, 150, 520)
  end, draw = function(key)
    local title, rows = "Tray", {}
    for _, t in noctalia.state.get("trayAll") or {} do if t.key == key then title = t.title end end
    for _, e in c.data.entries or {} do
      if e.separator then
        table.insert(rows, ui.separator({ key = "s" .. e.id }))
      else
        local text = string.rep("   ", e.depth) .. (if e.checked then "✓ " else "") .. e.label
        if e.parent then
          table.insert(rows, dim("h" .. e.id, text))
        else
          table.insert(rows, ui.button({ key = "e" .. e.id, text = text, variant = "ghost", contentAlign = "start",
            controlSize = "sm", enabled = e.enabled, onClick = function() trayRun({ "click", key, tostring(e.id) }) end }))
        end
      end
    end
    return title, nil, rows, nil
  end }

  ------------------------------------------------------------ downloads
  -- The Download Manager's own popup (see its INTEGRATION.md): we feed it the snapshot file it publishes,
  -- the service passes its commands back, and its tree is shown as the menu's contents.
  local popup, tree, published = nil, nil, nil
  local function snapshot()
    local runtime = noctalia.getenv("XDG_RUNTIME_DIR") or "/run/user/1000"
    local raw = noctalia.readFile(runtime .. "/noctalia-downloads.json")
    if raw and raw ~= published then
      published = raw
      noctalia.state.set("dl.data", raw)
    end
  end
  V.downloads = { size = { 506, 560 }, live = true, reset = function()
    popup, tree, published = popup, nil, nil
  end, load = function()
    snapshot()
    if tree then return end
    if not popup then
      popup = require("./downloads/view.luau")({
        render = function(node) tree = node c.render() end,
        close = function() c.dismiss() end,
        setNeedsFrameTick = function() end,
      })
    end
    -- A moment for the snapshot to arrive before the popup first draws.
    noctalia.runAsync({ "sleep", "0.05" }, function() popup.open() end)
  end, tree = function() return tree end, height = function()
    -- Their popup measures itself only on screen, so size it from the same snapshot it draws.
    local data = noctalia.json.decode(published or "")
    if type(data) ~= "table" then return nil end
    local h = 104 + (if data.net then 70 else 0)
    local sections = 0
    for key, row in { pending = 110, active = 84, failed = 62, finished = 56 } do
      local n = #(data[key] or {})
      if n > 0 then sections += 1 h += 28 + n * (row + 8) end
    end
    return math.clamp(h + (if sections == 0 then 90 else 0), 270, 560)
  end }

  -- Its approval prompt, shown the same way when the Download Manager asks for it (external_prompt).
  local prompt, promptTree = nil, nil
  V.approve = { size = { 572, 660 }, live = true, anchor = "downloads", reset = function()
    if prompt then prompt.close() end
    promptTree, published = nil, nil
  end, load = function()
    snapshot()
    if promptTree or V.approve.opening then return end
    V.approve.opening = true
    if not prompt then
      prompt = require("./downloads/approve.luau")({
        render = function(node) promptTree = node c.render() end,
        close = function() c.dismiss() end,
        setNeedsFrameTick = function() end,
      })
    end
    -- A moment for the snapshot to arrive and the chime to load.
    noctalia.runAsync({ "sleep", "0.2" }, function()
      V.approve.opening = false
      if V.approve.shown() then prompt.open() end
    end)
  end, tree = function() return promptTree end, key = function(name)
    if prompt then prompt.key(if name == "enter" then "Return" else "Tab") end
  end }

  ------------------------------------------------------------ phone
  V.phone = { size = { 320, 290 }, load = function()
    local d = c.data
    sh([=[kdeconnect-cli -l --id-name-only 2>/dev/null | head -1; id=$(kdeconnect-cli -a --id-only 2>/dev/null | head -1); echo "=$id";
      [ -n "$id" ] && busctl --user get-property org.kde.kdeconnect /modules/kdeconnect/devices/$id/battery org.kde.kdeconnect.device.battery charge 2>/dev/null]=], function(res)
      local first, id, rest = string.match(res.stdout or "", "^(.-)\n?=([^\n]*)\n?(.*)$")
      d.loaded = true
      d.name = first and string.match(first, "^%S+ (.+)$")
      d.id = id ~= "" and id or nil
      d.battery = tonumber(string.match(rest or "", "i (%d+)") or "")
      c.render()
    end)
  end, draw = function()
    local d, rows = c.data, {}
    if d.loaded then
      table.insert(rows, entry("dev", "device-mobile", d.name or "No paired phone",
        if d.id then "Connected" .. (if d.battery then " · battery " .. d.battery .. "%" else "") else "Not reachable", d.id ~= nil))
      if d.id then
        local base = "kdeconnect-cli -d " .. quote(d.id) .. " "
        table.insert(rows, entry("ring", "bell-ringing", "Ring phone", nil, false, function() c.act(base .. "--ring") end))
        table.insert(rows, entry("ping", "send", "Send ping", nil, false, function() c.act(base .. "--ping") end))
        table.insert(rows, entry("clip", "clipboard", "Send clipboard", nil, false, function() c.act(base .. "--send-clipboard") end))
      end
    end
    return "Phone", nil, rows, panelCmd("icefish/phone-connect:details")
  end, height = function()
    if not c.data.loaded then return nil end
    return c.head + 56 + (if c.data.id then 3 * 44 else 0) + 6
  end }

  ------------------------------------------------------------ battery
  V.battery = { size = { 320, 390 }, load = function()
    local d = c.data
    local path = noctalia.state.get("batteryPath")
    local name = path and string.match(path, "[^/]+$") or "none"
    sh("powerprofilesctl get; powerprofilesctl list | sed -n 's/^[* ] \\([a-z-]*\\):$/\\1/p'; echo ---; upower -i " .. quote("/org/freedesktop/UPower/devices/battery_" .. name) .. " | grep -E 'time to|energy-rate'", function(res)
      local head, tail = string.match(res.stdout or "", "^(.-)%-%-%-\n(.*)$")
      if not head then return end
      local lines = {}
      for l in string.gmatch(head, "[^\n]+") do table.insert(lines, l) end
      d.profile = table.remove(lines, 1)
      d.profiles = lines
      d.time = string.match(tail, "time to [%a]+:%s*([^\n]+)")
      d.rate = string.match(tail, "energy%-rate:%s*([^\n]+)")
      c.render()
    end)
  end, draw = function()
    local d = c.data
    local path = noctalia.state.get("batteryPath")
    local percent = path and tonumber(read(path .. "/capacity")) or 0
    local status = path and read(path .. "/status") or ""
    local rows = not path and { label("No battery", { key = "p" }) } or {
      label(percent .. "% · " .. status, { key = "p" }),
      ui.progress({ key = "bar", progress = percent / 100, height = 6, radius = 3, fill = "on_surface", track = "on_surface/0.15" }),
      dim("t", (if d.time then d.time .. (if status == "Charging" then " to full" else " left") else "") .. (if d.rate then "  " .. d.rate else "")),
    }
    for _, name in d.profiles or {} do
      table.insert(rows, entry("pp" .. name, if name == "performance" then "bolt" elseif name == "balanced" then "scale" else "leaf",
        name, nil, name == d.profile, function() c.act("powerprofilesctl set " .. quote(name)) end))
    end
    local boost = noctalia.state.get("boost") -- unknown without the ppd-noboost service
    if boost ~= nil then
      table.insert(rows, entry("boost", if boost then "rocket" else "rocket-off", "CPU boost", if boost then "On" else "Off", boost, c.toggleBoost))
    end
    return "Battery", nil, rows, panelCmd("piero-93/battery-power-management:panel")
  end, height = function()
    if not c.data.profiles then return nil end
    local boost = noctalia.state.get("boost") ~= nil
    return c.head + 66 + #c.data.profiles * 44 + (if boost then 58 else 0)
  end }

  ------------------------------------------------------------ launcher
  local icons = {}
  local matches, open = {}, nil -- the apps listed now, and how to start one
  V.launcher = { size = { 340, 480 }, key = function(name)
    if #matches == 0 then return end
    local at = math.clamp(c.data.selected or 1, 1, #matches)
    if name == "up" then c.data.selected = (at - 2) % #matches + 1
    elseif name == "down" then c.data.selected = at % #matches + 1
    elseif name == "enter" then open(matches[at]) return end
    c.render()
  end, load = function()
    local d = c.data
    if d.apps then return end
    noctalia.runAsync({ "/usr/bin/python3", "-I", plugin .. "apps.py" }, function(res)
      d.apps = noctalia.json.decode(res.stdout or "") or {}
      c.render()
    end, 8000)
  end, draw = function()
    local d, rows = c.data, {}
    local query = string.lower(d.query or "")
    local found = {}
    for _, app in d.apps or {} do
      if query == "" or string.find(string.lower(app.name), query, 1, true) then table.insert(found, app) end
    end
    open = function(app) run("gtk-launch " .. quote(app.id)) end
    matches = table.move(found, 1, math.min(#found, 25), 1, {})
    local selected = math.clamp(d.selected or 1, 1, math.max(#matches, 1))
    for i, app in matches do
      if icons[app.id] == nil then
        icons[app.id] = if string.sub(app.icon, 1, 1) == "/" then app.icon else noctalia.appIconPath(app.icon, 48) or false
      end
      table.insert(rows, ui.row({ key = "app" .. app.id, gap = 10, align = "center", padding = 7, radius = 10,
        fill = if i == selected then "on_surface/0.18" else "on_surface/0.06", onClick = function() open(app) end }, {
        if icons[app.id] then ui.image({ path = icons[app.id], width = 22, height = 22, fit = "contain" })
          else ui.glyph({ name = "app-window", size = 20, color = "on_surface" }),
        label(app.name, { fontSize = 12, maxWidth = 240 }),
      }))
    end
    local search = ui.input({ key = "search", placeholder = "Search apps", focus = true,
      onChange = function(v) d.query = v d.selected = 1 c.render() end,
      onSubmit = function() if matches[selected] then open(matches[selected]) end end })
    return "Apps", nil, rows, panelCmd("launcher"), search, matches[selected] and "app" .. matches[selected].id
  end }

  ------------------------------------------------------------ clipboard
  local clip = plugin .. "clip.py"
  local function clipRun(args, cb)
    local argv = { "/usr/bin/python3", "-I", clip }
    for _, a in args do table.insert(argv, a) end
    noctalia.runAsync(argv, cb or function() end, 8000)
  end
  local function take(e)
    noctalia.state.set("paste", { id = e.id, kind = e.kind, at = noctalia.nowMs() })
  end
  local function selection()
    local count = math.min(#(c.data.list or {}), 30)
    return math.clamp(c.data.selected or 1, 1, math.max(count, 1)), count
  end
  V.clipboard = { size = { 340, 520 }, key = function(name)
    local selected, count = selection()
    if count == 0 then return end
    if name == "up" then c.data.selected = (selected - 2) % count + 1
    elseif name == "down" then c.data.selected = selected % count + 1
    elseif name == "enter" then take(c.data.list[selected]) return end
    c.render()
  end, load = function()
    local d = c.data
    clipRun({ "list" }, function(res)
      d.list = noctalia.json.decode(res.stdout or "") or {}
      c.render()
    end)
  end, draw = function()
    local d, rows = c.data, {}
    for i, e in d.list or {} do
      if i > 30 then break end
      local body
      if e.kind == "image" then
        body = ui.column({ key = "body", flexGrow = 1, gap = 3, onClick = function() take(e) end }, {
          ui.image({ key = "img", path = e.file, width = 240, height = 110, radius = 6, fit = "contain" }),
          dim("meta", "Image · " .. bytes(e.size) .. " · " .. os.date(clock, e.at)),
        })
      else
        body = ui.column({ key = "body", flexGrow = 1, gap = 3, onClick = function() take(e) end }, {
          ui.label({ key = "txt", text = e.preview, fontSize = 12, color = "on_surface", maxLines = 3, maxWidth = 240 }),
          dim("meta", os.date(clock, e.at)),
        })
      end
      table.insert(rows, ui.row({ key = "clip" .. e.id, gap = 6, align = "center", padding = 8, radius = 10,
        fill = if i == selection() then "on_surface/0.18" else "on_surface/0.05",
        border = if i == selection() then "on_surface/0.45" else "on_surface/0.08", borderWidth = 1 }, {
        body,
        ui.button({ glyph = "x", variant = "ghost", controlSize = "sm",
          onClick = function() clipRun({ "delete", e.id }, function() c.reload() end) end }),
      }))
    end
    if d.list and #rows == 0 then table.insert(rows, dim("none", "Nothing copied yet")) end
    local clear = ui.button({ key = "clear", glyph = "trash", variant = "ghost", controlSize = "sm", tooltip = "Clear history",
      onClick = function() clipRun({ "clear" }, function() c.reload() end) end })
    local chosen = (d.list or {})[selection()]
    return "Clipboard", clear, rows, nil, nil, chosen and "clip" .. chosen.id
  end, height = function()
    local list = c.data.list
    if not list then return nil end
    local h = c.head
    for i, e in list do
      if i > 30 then break end
      h += if e.kind == "image" then 154 else 42 + math.clamp(math.ceil(#(e.preview or "") / 34), 1, 3) * 16
    end
    return math.clamp(h + (if #list == 0 then 30 else 0), 160, 520)
  end }

  ------------------------------------------------------------ session
  local lock = home .. "/.local/share/hazel-lock/lock"
  V.session = { size = { 290, 330 }, draw = function()
    local rows = {}
    local function row(key, glyph, title, cmd, confirm)
      local armed = c.data.armed == key
      table.insert(rows, entry(key, glyph, if armed then "Click again to " .. string.lower(title) else title, nil, armed, function()
        if confirm and not armed then c.data.armed = key c.render() else run(cmd) end
      end))
    end
    row("lock", "lock", "Lock", quote(lock))
    row("sleep", "moon", "Lock and suspend", quote(lock) .. " --suspend")
    row("logout", "logout", "Log out", "noctalia msg session logout", true)
    row("reboot", "refresh", "Reboot", "noctalia msg session reboot", true)
    row("off", "power", "Shut down", "noctalia msg session shutdown", true)
    return "Session", nil, rows, nil
  end, height = function() return c.head + 5 * 44 end }

  return V
end
