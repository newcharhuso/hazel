--!nonstrict
-- Collects windows, per-monitor tiling, media art, network speed and battery.
local SLOTS = 4
local system = require("./lib/system.luau")
-- Per-monitor size factors that replace the automatic one ("scale" in the user's config).
local OVERRIDE = system.config().scale or {}
local WIDE, NARROW = 196, 48
local PINNED = system.config().pinned or {}

local slots = {}
local icons = {}
local pending, again = false, false
local artUrl, artPath = nil, nil

local function icon(name)
  if icons[name] == nil then icons[name] = noctalia.appIconPath(name, 48) or false end
  return icons[name] or nil
end

-- The workspaces each monitor's indicator shows: those assigned to it by a workspace rule, plus any
-- that currently live on it (such as another monitor's after it was unplugged).
local function spaces(clients, monitors, workspaces, rules)
  local result = {}
  for _, m in monitors do
    local ids = {}
    for _, r in rules do
      local id = tonumber(r.workspaceString)
      if id and id > 0 and r.monitor == m.name then ids[id] = true end
    end
    for _, w in workspaces do
      if type(w.id) == "number" and w.id > 0 then ids[w.id] = if w.monitor == m.name then true else nil end
    end
    local list = {}
    for id in ids do
      local used = false
      for _, c in clients do if c.mapped and c.workspace.id == id then used = true break end end
      table.insert(list, { id = id, used = used, active = m.activeWorkspace.id == id })
    end
    table.sort(list, function(x, y) return x.id < y.id end)
    result[m.name] = list
  end
  noctalia.state.set("spaces", result)
end

-- A program with both a dock icon and a tray item shows only in the dock, which then also offers the item's
-- action and menu. Names differ between the two ("spotify" / "spotify-client"), so compare them loosely.
local lastApps, lastTray = {}, {}
local function plain(s) return (string.gsub(string.lower((string.gsub(s or "", "_status_icon.*$", ""))), "[^%a%d]", "")) end
local function same(a, b) return #a >= 4 and #b >= 4 and (string.find(a, b, 1, true) ~= nil or string.find(b, a, 1, true) ~= nil) end
local function publishApps()
  local rest, taken = {}, {}
  for _, app in lastApps do app.tray = nil end
  for _, entry in lastTray do
    local found = nil
    for _, app in lastApps do
      for _, mine in { plain(app.id), plain(app.class) } do
        for _, theirs in { plain(entry.id), plain(entry.title) } do
          if not found and not app.tray and same(mine, theirs) then found = app end
        end
      end
    end
    if found then found.tray = entry.key taken[entry.key] = true else table.insert(rest, entry) end
  end
  noctalia.state.set("apps", lastApps)
  noctalia.state.set("tray", rest)
  noctalia.state.set("trayAll", lastTray)
end

local function apply(clients, monitors)
  local active, tiled = nil, {}
  for _, c in clients do
    if c.focusHistoryID == 0 then active = c.address end
  end
  for _, m in monitors do
    -- A special workspace is an overlay: the view follows the normal workspace underneath it.
    local shown = m.activeWorkspace.name
    local n = 0
    for _, c in clients do
      if c.mapped and not c.hidden and not c.floating and c.monitor == m.id and c.workspace.name == shown then n += 1 end
    end
    tiled[m.name] = n >= 1
  end
  -- Size follows each monitor's logical height (resolution divided by scaling): 1200 is 1.0.
  table.sort(monitors, function(x, y) return x.name < y.name end)
  for i = 1, SLOTS do
    local m, id = monitors[i], "slot" .. i
    if m then
      local rotated = (m.transform or 0) % 2 == 1
      local height = (if rotated then m.width else m.height) / m.scale
      local k = OVERRIDE[m.name] or math.clamp(height / 1200, 0.85, 1.35)
      local small = tiled[m.name] == true
      local width = math.floor((if small then NARROW else WIDE) * k + 0.5)
      local old = slots[i]
      if not old or old.output ~= m.name then
        noctalia.layer.configure(id, { output = m.name, width = width, exclusiveZone = "auto" })
        noctalia.layer.show(id)
        slots[i] = { output = m.name, width = width }
      elseif old.width ~= width then
        -- Changing mode: windows get their new space at once, while the surface stays wide enough for
        -- the cards to travel between the two shapes; it shrinks to fit when they have arrived.
        local slot = { output = m.name, width = width, surface = math.max(old.surface or old.width, width) }
        slots[i] = slot
        noctalia.layer.configure(id, { output = m.name, width = slot.surface, exclusiveZone = width })
        noctalia.runAsync({ "sleep", "0.55" }, function()
          if slots[i] ~= slot then return end
          slot.surface = nil
          noctalia.layer.configure(id, { output = m.name, width = slot.width, exclusiveZone = "auto" })
        end)
      end
      noctalia.state.set("view." .. m.name, { compact = small, k = k, width = width,
        h = math.floor((if rotated then m.width else m.height) / m.scale) })
    elseif slots[i] then
      noctalia.layer.hide(id)
      slots[i] = nil
    end
  end

  local apps, byClass = {}, {}
  for _, p in PINNED do
    local app = { id = p.id, class = p.class, icon = icon(p.id), pinned = true, windows = {} }
    table.insert(apps, app)
    byClass[string.lower(p.class)] = app
  end
  for _, c in clients do
    if c.mapped and c.class ~= "" then
      local key = string.lower(c.class)
      local app = byClass[key]
      if not app then
        app = { id = c.class, class = c.class, icon = icon(c.class), pinned = false, windows = {} }
        byClass[key] = app
        table.insert(apps, app)
      end
      table.insert(app.windows, c.address)
      if c.address == active then app.active = true end
    end
  end
  lastApps = apps
  publishApps()
end

local function refresh()
  if pending then again = true return end
  pending = true
  noctalia.runAsync("hyprctl -j clients; printf '\\036'; hyprctl -j monitors; printf '\\036'; hyprctl -j workspaces; printf '\\036'; hyprctl -j workspacerules", function(res)
    pending = false
    local parts = string.split(res.stdout or "", "\30")
    local clients = parts[1] and noctalia.json.decode(parts[1])
    local monitors = parts[2] and noctalia.json.decode(parts[2])
    if clients and monitors then
      spaces(clients, monitors, parts[3] and noctalia.json.decode(parts[3]) or {}, parts[4] and noctalia.json.decode(parts[4]) or {})
      apply(clients, monitors)
    end
    if again then again = false refresh() end
  end, 5000)
end

local EVENTS = { openwindow = true, closewindow = true, movewindowv2 = true, workspacev2 = true,
  focusedmonv2 = true, changefloatingmode = true, activespecial = true, activewindowv2 = true,
  monitoraddedv2 = true, monitorremoved = true, fullscreen = true,
  createworkspacev2 = true, destroyworkspacev2 = true, moveworkspacev2 = true }
noctalia.compositor.subscribe({}, function(event)
  if EVENTS[event] or event == "reset" then refresh() end
end)

-- Watches the Download Manager's snapshot file (see its INTEGRATION.md) for approval requests.
local lastPrompt = nil -- `promptRequest` value last seen in the snapshot

local function watchPrompt()
  local runtime = noctalia.getenv("XDG_RUNTIME_DIR") or "/run/user/1000"
  local snapshot = noctalia.json.decode(noctalia.readFile(runtime .. "/noctalia-downloads.json") or "")
  if type(snapshot) == "table" then
    local asked = snapshot.promptRequest or 0
    if lastPrompt and asked ~= lastPrompt and asked > 0 then
      noctalia.state.set("ownRequest", { kind = "approve", keep = true, at = noctalia.nowMs() })
    end
    lastPrompt = asked
  end
end

-- Unread notifications: those recorded (notes.py) since our notifications menu was last looked at.
local RUNTIME = noctalia.getenv("XDG_RUNTIME_DIR") or "/run/user/1000"
local unreadShown = nil
local function unread()
  local seen = tonumber(noctalia.readFile(RUNTIME .. "/hazel-notifications-seen") or "") or 0
  local list = noctalia.json.decode(noctalia.readFile(RUNTIME .. "/hazel-notifications.json") or "") or {}
  local n = 0
  for _, e in list do if e.ms > seen then n += 1 end end
  if n ~= unreadShown then
    unreadShown = n
    noctalia.state.set("unread", n)
  end
end
noctalia.runStream("exec /usr/bin/python3 -I \"" .. noctalia.expandPath("~/.local/share/noctalia/plugins/hazel-sidebar/notes.py") .. "\"", unread)

-- Weather, from the cache Noctalia's weather service keeps.
local function weather()
  local cache = noctalia.json.decode(noctalia.readFile(noctalia.expandPath("~/.cache/noctalia/weather.json")) or "")
  local s = type(cache) == "table" and cache.snapshot
  if not s or not s.current then return end
  local days = {}
  for _, d in s.forecast_days or {} do
    local y, m, day = string.match(d.date_iso or "", "(%d+)-(%d+)-(%d+)")
    if y and #days < 5 then
      local at = os.time({ year = tonumber(y), month = tonumber(m), day = tonumber(day), hour = 12 })
      table.insert(days, { name = system.short(os.date("%a", at), 2), code = d.weather_code, max = d.temperature_max_c, min = d.temperature_min_c })
    end
  end
  noctalia.state.set("weather", { place = s.location_name or "", temp = s.current.temperature_c, feels = s.current.apparent_temperature_c,
    code = s.current.weather_code, day = s.current.is_day == true, days = days })
end

-- The machine's battery and mains supply, whatever they are called; a desktop has no battery.
local SUPPLY = "/sys/class/power_supply/"
local battery, mains = nil, nil
for _, name in noctalia.listDir(SUPPLY) or {} do
  local kind = noctalia.string.trim(noctalia.readFile(SUPPLY .. name .. "/type") or "")
  local scope = noctalia.string.trim(noctalia.readFile(SUPPLY .. name .. "/scope") or "")
  if kind == "Battery" and scope ~= "Device" then battery = battery or SUPPLY .. name end
  if kind == "Mains" then mains = mains or SUPPLY .. name end
end
noctalia.state.set("batteryPath", battery or false)

-- Optional companions: their tiles show only where they are installed.
local has = {
  downloads = noctalia.fileExists(noctalia.expandPath("~/.local/share/noctalia/plugins/downloads/plugin.toml")),
  phone = noctalia.commandExists("kdeconnect-cli"),
}
noctalia.state.set("has", has)
local boostUnit = false

local function stats()
  noctalia.state.set("battery", battery and tonumber(noctalia.readFile(battery .. "/capacity") or "") or false)
  noctalia.state.set("charging", mains ~= nil and string.find(noctalia.readFile(mains .. "/online") or "", "1") ~= nil)
  -- Do Not Disturb, and caffeine: Noctalia holds a logind idle inhibitor while caffeine is on.
  noctalia.runAsync("noctalia msg notification-dnd-status; systemd-inhibit --list --no-legend --no-pager", function(res)
    local first, rest = string.match(res.stdout or "", "^([^\n]*)\n(.*)$")
    if not first then return end
    noctalia.state.set("dnd", string.find(first, "on") ~= nil or string.find(first, "true") ~= nil)
    local awake = false
    for line in string.gmatch(rest, "[^\n]+") do
      if string.find(line, " noctalia ", 1, true) and string.find(line, "idle", 1, true) then awake = true end
    end
    noctalia.state.set("caffeine", awake)
  end, 5000)
  if not boostUnit then return end
  -- Boost is off while ppd-noboost is active; the global sysfs flag stays 1 (see the cpu-boost plugin).
  noctalia.runAsync({ "systemctl", "is-active", "ppd-noboost.service" }, function(res)
    noctalia.state.set("boost", noctalia.string.trim(res.stdout or "") ~= "active")
  end, 5000)
end
noctalia.runAsync({ "systemctl", "cat", "ppd-noboost.service" }, function(res)
  boostUnit = res.exitCode == 0
  if boostUnit then stats() end
end, 5000)

-- The hover popup: placed beside the sidebar, level with the icon pointed at, and sized to its text.
noctalia.state.watch("tip", function(tip)
  if type(tip) ~= "table" or not tip.title then noctalia.layer.hide("tip") return end
  local longest = utf8.len(tip.title) or #tip.title
  for _, line in tip.lines do longest = math.max(longest, utf8.len(line) or #line) end
  local width = math.clamp(math.floor(longest * 7.6) + 30, 120, 290)
  local height = 38 + #tip.lines * 19
  noctalia.layer.configure("tip", { output = tip.output, anchors = { "top", "left" }, width = width, height = height,
    margins = { left = tip.x, top = math.max(math.floor(tip.y - height / 2), 10) } })
  noctalia.layer.show("tip")
end)

noctalia.state.watch("toggle", function(request)
  if not request or noctalia.nowMs() - request.at > 3000 then return end
  local command = if request.kind == "dnd" then "notification-dnd-toggle"
    elseif noctalia.state.get("caffeine") then "caffeine-disable" else "caffeine-enable"
  noctalia.runAsync({ "noctalia", "msg", command }, function()
    noctalia.runAsync({ "sleep", "0.3" }, stats)
  end, 5000)
end)

-- Who is using the microphone, a camera or the screen (privacy.py).
noctalia.runStream("exec /usr/bin/python3 -I \"" .. noctalia.expandPath("~/.local/share/noctalia/plugins/hazel-sidebar/privacy.py") .. "\"", function(line)
  local value = noctalia.json.decode(line)
  if value then noctalia.state.set("privacy", value) end
end)

local function media()
  local p = noctalia.mediaPlayer()
  if not p or p.status == "Stopped" or p.title == "" then
    noctalia.state.set("media", false)
    return
  end
  if p.artUrl ~= artUrl then
    artUrl, artPath = p.artUrl, nil
    if string.sub(p.artUrl, 1, 7) == "file://" then
      artPath = string.gsub(string.sub(p.artUrl, 8), "%%(%x%x)", function(h) return string.char(tonumber(h, 16)) end)
    elseif string.sub(p.artUrl, 1, 4) == "http" then
      local url, dest = p.artUrl, noctalia.pluginDataDir() .. "/art"
      noctalia.download(url, dest .. tostring(os.time()), function(ok)
        if ok and url == artUrl then artPath = dest .. tostring(os.time()) end
      end)
    end
  end
  noctalia.state.set("media", { title = p.title, artist = table.concat(p.artists, ", "), art = artPath, playing = p.status == "Playing" })
end

local function tray()
  local script = noctalia.expandPath("~/.local/share/noctalia/plugins/hazel-sidebar/tray.py")
  noctalia.runAsync({ "/usr/bin/python3", "-I", script, "list", noctalia.pluginDataDir() }, function(res)
    local list = noctalia.json.decode(res.stdout or "")
    if not list then return end
    for _, entry in list do
      -- Plain icon names are resolved through the icon theme.
      if string.sub(entry.icon, 1, 1) ~= "/" then entry.icon = icon(if entry.icon ~= "" then entry.icon else entry.id) or "" end
    end
    lastTray = list
    publishApps()
  end, 5000)
end

-- Our own menus: the clicked icon stretches out of the sidebar into the menu, as one shape.
local own = nil -- { id, kind, mx, my, mw, mh }

-- While some menus are open a Hyprland submap (hyprland.lua) turns a few keys into theirs.
local SUBMAPS = { clipboard = "hazelclip", approve = "hazelprompt", launcher = "hazelmenu", session = "hazelsession" }
local keyMode = "reset"
local function menuKeys(kind)
  local mode = SUBMAPS[kind or ""] or "reset"
  if mode == keyMode then return end
  keyMode = mode
  noctalia.runAsync({ "hyprctl", "dispatch", "hl.dsp.submap(\"" .. mode .. "\")" })
end

local pasting = nil -- kind of the entry to paste once the menu is gone

local function closeOwn()
  menuKeys(nil)
  if not own then return end
  noctalia.state.set("menuClose", own.id)
  own = nil
end

local HIDDEN = { launcher = true, clipboard = true, session = true }

local function openOwn(kind, revealed, keep)
  if own and own.kind == kind then
    if not keep then closeOwn() end
    return
  end
  noctalia.runAsync("hyprctl cursorpos; hyprctl -j monitors | tr -d '\\n'", function(res)
    local x, y, screens = string.match(res.stdout or "", "^(%-?%d+), (%-?%d+)\n(.*)$")
    if not x then return end
    x, y = tonumber(x), tonumber(y)
    for _, m in noctalia.json.decode(screens) or {} do
      local mw, mh = m.width / m.scale, m.height / m.scale
      if x >= m.x and x < m.x + mw and y >= m.y and y < m.y + mh then
        local side = nil
        for _, slot in slots do if slot.output == m.name then side = slot.width end end
        local layout = noctalia.state.get("layout." .. m.name)
        local card = nil
        local anchor = if kind == "approve" then "downloads" else kind
        for _, s in layout and layout.spots or {} do if s.kind == anchor then card = s.card end end
        if side and not card and HIDDEN[kind] and not revealed then
          noctalia.state.set("reveal", { output = m.name, kind = kind })
          noctalia.runAsync({ "sleep", "0.2" }, function() openOwn(kind, true) end)
          return
        end
        if not side or not card then return end
        local id = noctalia.nowMs()
        local width, height = math.floor(mw), math.floor(mh)
        noctalia.state.set("menu", { id = id, kind = kind, output = m.name, side = side, sw = width, sh = height })
        -- The approval prompt and the launcher take the keyboard while they are up, like the originals.
        noctalia.layer.configure("menu", { output = m.name, keyboard = if kind == "approve" or kind == "launcher" then "exclusive" else "on_demand" })
        noctalia.layer.show("menu")
        menuKeys(kind)
        own = { id = id, kind = kind, mx = m.x, my = m.y, mw = mw, mh = mh }
        -- Blank the sidebar's card only once the identical copy is on screen.
        noctalia.runAsync({ "sleep", "0.06" }, function()
          if own and own.id == id then noctalia.state.set("openMenu", { output = m.name, card = card }) end
        end)
        return
      end
    end
  end, 3000)
end

noctalia.state.watch("ownRequest", function(request)
  if request then openOwn(request.kind, false, request.keep) end
end)
noctalia.state.watch("menuDismiss", function() closeOwn() end)
-- Left click on a tray icon; apps that offer nothing but a menu get the menu.
noctalia.state.watch("trayActivate", function(request)
  if not request or noctalia.nowMs() - request.at > 3000 then return end
  closeOwn()
  local script = noctalia.expandPath("~/.local/share/noctalia/plugins/hazel-sidebar/tray.py")
  noctalia.runAsync({ "/usr/bin/python3", "-I", script, "activate", request.key }, function(res)
    if res.exitCode == 3 then openOwn("tray:" .. request.key) end
  end, 6000)
end)

-- Download Manager: build the copy of its popup, and pass the popup's commands on to it.
noctalia.runAsync({ "/usr/bin/python3", "-I", noctalia.expandPath("~/.local/share/noctalia/plugins/hazel-sidebar/downloads_ui.py") })
noctalia.state.watch("dl.cmd", function(payload)
  local cmd = type(payload) == "string" and noctalia.json.decode(payload)
  if not cmd or noctalia.nowMs() - (cmd.n or 0) > 5000 then return end
  noctalia.runAsync({ "noctalia", "msg", "plugin", "local/downloads:engine", "all", "cmd", payload })
end)

noctalia.state.watch("paste", function(request)
  if not request or not own or noctalia.nowMs() - request.at > 3000 then return end
  local script = noctalia.expandPath("~/.local/share/noctalia/plugins/hazel-sidebar/clip.py")
  noctalia.runAsync({ "/usr/bin/python3", "-I", script, "copy", request.id }, function(res)
    if res.exitCode ~= 0 then noctalia.notifyError("Clipboard", "Could not copy that entry") return end
    pasting = request.kind
    closeOwn()
  end, 8000)
end)

noctalia.state.watch("islandDone", function()
  if own then return end
  noctalia.state.set("openMenu", {})
  noctalia.state.set("reveal", {})
  noctalia.runAsync({ "sleep", "0.08" }, function()
    if own then return end
    noctalia.layer.hide("menu")
    local kind = pasting
    pasting = nil
    if not kind then return end
    -- Give focus a moment to return to the window, then paste as Noctalia did: Ctrl+V for images, else Ctrl+Shift+V.
    -- Hyprland sends the shortcut itself: a virtual keyboard (wtype) would pop up the keyboard-layout indicator.
    noctalia.runAsync({ "sleep", "0.15" }, function()
      local mods = if kind == "image" then "CTRL" else "CTRL SHIFT"
      noctalia.runAsync({ "hyprctl", "dispatch", "hl.dsp.send_shortcut({ mods = \"" .. mods .. "\", key = \"V\" })" })
    end)
  end)
end)

local function watchOwn()
  if not own or own.kind == "approve" or noctalia.state.get("menuHold") == true then return end
  noctalia.runAsync({ "hyprctl", "cursorpos" }, function(res)
    local x, y = string.match(res.stdout or "", "(%-?%d+), (%-?%d+)")
    if not own or not x then return end
    x, y = tonumber(x), tonumber(y)
    if x < own.mx or x >= own.mx + own.mw or y < own.my or y >= own.my + own.mh then closeOwn() end
  end, 2000)
end

-- noctalia msg plugin local/hazel-sidebar:state all tray <item key>   (also: menu <kind>, toggle dnd|caffeine)
function onIpc(event, payload)
  if event == "toggle" and (payload == "dnd" or payload == "caffeine") then
    noctalia.state.set("toggle", { kind = payload, at = noctalia.nowMs() })
  end
  if event == "menu" and payload then openOwn(payload) end
  if event == "tray" and payload then openOwn("tray:" .. payload) end
end

noctalia.state.set("tip", {})

-- Leave the key submap behind if a reload interrupted an open menu.
noctalia.runAsync({ "hyprctl", "dispatch", "hl.dsp.submap(\"reset\")" })

local ticks = 0
noctalia.setUpdateInterval(1000)
function update()
  ticks += 1
  media()
  watchPrompt()
  unread()
  if ticks % 2 == 0 then stats() end
  if ticks % 30 == 0 then weather() end
  if ticks % 4 == 0 then tray() end
  watchOwn()
  -- Catches changes that emit no event, such as the first paint after login.
  if ticks % 5 == 1 then refresh() end
end

watchPrompt()
unread()
weather()
stats()
refresh()
tray()
