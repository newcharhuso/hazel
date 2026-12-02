--!nonstrict
-- Our own Wi-Fi, Bluetooth and sound menus. The clicked icon stretches out of the sidebar into the menu:
-- a tab around the icon and the panel beside the sidebar form one shape, joined by curved corners.
local tree = require("./lib/tree.luau")
local makeViews = require("./lib/views.luau")
local FONT = "JetBrainsMono NF SemiBold"
local OPEN, CLOSE = 360, 220 -- ms
local menu = noctalia.state.get("menu")
local t, closing = 0, false
local data, asking, password, note = {}, nil, "", nil
local render, refresh

local function quote(s) return "'" .. string.gsub(s, "'", "'\\''") .. "'" end
local function sh(cmd, cb) noctalia.runAsync({ "sh", "-c", "LC_ALL=C.UTF-8; export LC_ALL; " .. cmd }, cb or function() end, 30000) end
local function act(cmd, message)
  note = message
  render()
  sh(cmd, function(res)
    note = if res.exitCode == 0 then nil else string.sub(noctalia.string.trim(res.stderr or res.stdout or "Failed"), 1, 120)
    refresh()
    render()
  end)
end

local function label(s, props)
  props = props or {}
  props.text, props.fontFamily, props.maxLines = s, FONT, 1
  props.fontSize = props.fontSize or 13
  props.color = props.color or "on_surface"
  return ui.label(props)
end

local function entry(key, glyph, title, detail, active, onClick)
  return ui.row({ key = key, gap = 10, align = "center", padding = 8, radius = 10, fill = if active then "on_surface/0.14" else "on_surface/0.06",
    border = if active then "on_surface/0.28" else "on_surface/0.08", borderWidth = 1,
    onClick = onClick }, {
    ui.glyph({ name = glyph, size = 16, color = "on_surface" }),
    ui.column({ flexGrow = 1, gap = 1 }, {
      label(title, { fontSize = 12, maxWidth = 200 }),
      detail and label(detail, { fontSize = 10, color = "on_surface/0.6" }) or nil,
    }),
    active and ui.glyph({ name = "check", size = 14, color = "on_surface" }) or nil,
  })
end

---------------------------------------------------------------- sound
local function percent(v)
  for _, channel in v or {} do return tonumber((string.match(channel.value_percent or "", "%d+"))) or 0 end
  return 0
end

local function loadSound()
  sh("pactl get-default-sink; pactl -f json list sinks | tr -d '\\n'; echo; pactl -f json list sink-inputs | tr -d '\\n'", function(res)
    local default, sinks, inputs = string.match(res.stdout or "", "^([^\n]*)\n([^\n]*)\n(.*)$")
    if not default then return end
    data = { default = default, sinks = noctalia.json.decode(sinks) or {}, inputs = noctalia.json.decode(inputs) or {} }
    render()
  end)
end

local function volumeRow(key, value, muted, setCommand, muteCommand)
  return ui.row({ key = key, gap = 10, align = "center" }, {
    ui.button({ glyph = if muted then "volume-off" else "volume", variant = "ghost", controlSize = "sm",
      onClick = function() act(muteCommand) end }),
    ui.slider({ key = key .. "s", flexGrow = 1, min = 0, max = if value > 100 then 150 else 100, step = 1, value = math.min(value, 150),
      onChange = function(v) sh(setCommand .. " " .. math.floor(tonumber(v) or 0) .. "%") end,
      onDragEnd = function() refresh() end }),
    label(value .. "%", { fontSize = 11, minWidth = 34 }),
  })
end

local function sound()
  local rows = {}
  for _, s in data.sinks or {} do
    if s.name == data.default then
      table.insert(rows, volumeRow("master", percent(s.volume), s.mute, "pactl set-sink-volume @DEFAULT_SINK@", "pactl set-sink-mute @DEFAULT_SINK@ toggle"))
    end
  end
  table.insert(rows, label("Output", { key = "h-out", fontSize = 11, color = "on_surface/0.6" }))
  for _, s in data.sinks or {} do
    table.insert(rows, entry("sink" .. s.index, "device-speaker", s.description or s.name, nil, s.name == data.default,
      function() act("pactl set-default-sink " .. quote(s.name)) end))
  end
  if #(data.inputs or {}) > 0 then table.insert(rows, label("Applications", { key = "h-app", fontSize = 11, color = "on_surface/0.6" })) end
  for _, i in data.inputs or {} do
    table.insert(rows, label((i.properties or {})["application.name"] or "Application", { key = "n" .. i.index, fontSize = 12 }))
    table.insert(rows, volumeRow("in" .. i.index, percent(i.volume), i.mute, "pactl set-sink-input-volume " .. i.index,
      "pactl set-sink-input-mute " .. i.index .. " toggle"))
  end
  return "Sound", nil, rows, "audio"
end

---------------------------------------------------------------- wifi
local function loadWifi()
  sh("nmcli radio wifi; nmcli -t -f NAME,TYPE connection show | grep ':802-11-wireless$'; echo ---; nmcli -t -f IN-USE,SIGNAL,SECURITY,SSID device wifi list --rescan " .. (if data.networks then "auto" else "no"), function(res)
    local head, list = string.match(res.stdout or "", "^(.-)%-%-%-\n(.*)$")
    if not head then return end
    local saved, enabled = {}, string.match(head, "^enabled") ~= nil
    for name in string.gmatch(head, "([^\n]+):802%-11%-wireless") do saved[(string.gsub(name, "\\:", ":"))] = true end
    local best, networks = {}, {}
    for line in string.gmatch(list, "[^\n]+") do
      local used, signal, security, ssid = string.match(line, "^([^:]*):(%d+):([^:]*):(.+)$")
      if ssid then
        ssid = string.gsub(string.gsub(ssid, "\\:", ":"), "\\\\", "\\")
        local n = best[ssid]
        if not n then
          n = { ssid = ssid, signal = 0, secure = security ~= "", saved = saved[ssid] == true }
          best[ssid] = n
          table.insert(networks, n)
        end
        n.signal = math.max(n.signal, tonumber(signal))
        if used == "*" then n.active = true end
      end
    end
    table.sort(networks, function(a, b)
      if a.active ~= b.active then return a.active == true end
      return a.signal > b.signal
    end)
    data = { enabled = enabled, networks = networks }
    render()
  end)
end

local function setAsking(ssid)
  asking, password = ssid, ""
  noctalia.state.set("menuHold", ssid ~= nil)
  render()
end

local function join()
  local ssid, secret = asking, password
  if not ssid or secret == "" then return end
  -- Hand the password to nmcli on stdin through a private runtime file, never on a command line.
  local file = (noctalia.getenv("XDG_RUNTIME_DIR") or "/run/user/1000") .. "/hazel-wifi"
  noctalia.writeFile(file, secret .. "\n")
  setAsking(nil)
  act("chmod 600 " .. quote(file) .. "; nmcli --ask device wifi connect " .. quote(ssid) .. " < " .. quote(file) .. " >/dev/null; r=$?; rm -f " .. quote(file) .. "; exit $r",
    "Connecting to " .. ssid .. "…")
end

local function wifi()
  local rows = {}
  for _, n in data.networks or {} do
    local detail = if n.active then "Connected · " .. n.signal .. "%" else (if n.saved then "Saved · " else "") .. n.signal .. "%" .. (if n.secure then " · secured" else " · open")
    table.insert(rows, entry("w" .. n.ssid, "wifi", n.ssid, detail, n.active, function()
      if n.active then act("nmcli connection down id " .. quote(n.ssid), "Disconnecting…")
      elseif n.saved then act("nmcli connection up id " .. quote(n.ssid), "Connecting to " .. n.ssid .. "…")
      elseif n.secure then setAsking(n.ssid)
      else act("nmcli device wifi connect " .. quote(n.ssid), "Connecting to " .. n.ssid .. "…") end
    end))
    if asking == n.ssid then
      table.insert(rows, ui.row({ key = "ask", gap = 6, align = "center" }, {
        ui.input({ key = "pw", flexGrow = 1, password = true, focus = true, placeholder = "Password",
          onChange = function(v) password = v end, onSubmit = function(v) password = v join() end }),
        ui.button({ glyph = "check", controlSize = "sm", onClick = join }),
        ui.button({ glyph = "x", variant = "ghost", controlSize = "sm", onClick = function() setAsking(nil) end }),
      }))
    end
  end
  local toggle = ui.toggle({ checked = data.enabled ~= false, onChange = function(v)
    act("nmcli radio wifi " .. (if v == "true" or v == true then "on" else "off"))
  end })
  return "Wi-Fi", toggle, rows, "network"
end

---------------------------------------------------------------- bluetooth
local function loadBluetooth()
  sh("bluetoothctl show | grep -c 'Powered: yes'; bluetoothctl devices Connected; echo ---; bluetoothctl devices Paired", function(res)
    local head, list = string.match(res.stdout or "", "^(.-)%-%-%-\n(.*)$")
    if not head then return end
    local connected, devices = {}, {}
    for mac in string.gmatch(head, "Device (%S+)") do connected[mac] = true end
    for mac, name in string.gmatch(list, "Device (%S+) ([^\n]+)") do
      table.insert(devices, { mac = mac, name = name, active = connected[mac] == true })
    end
    table.sort(devices, function(a, b)
      if a.active ~= b.active then return a.active end
      return a.name < b.name
    end)
    data = { enabled = string.match(head, "^1") ~= nil, devices = devices }
    render()
  end)
end

local function bluetooth()
  local rows = {}
  for _, d in data.devices or {} do
    table.insert(rows, entry("b" .. d.mac, "bluetooth", d.name, if d.active then "Connected" else "Paired", d.active, function()
      act("timeout 20 bluetoothctl " .. (if d.active then "disconnect " else "connect ") .. quote(d.mac),
        (if d.active then "Disconnecting " else "Connecting ") .. d.name .. "…")
    end))
  end
  local toggle = ui.toggle({ checked = data.enabled == true, onChange = function(v)
    act("bluetoothctl power " .. (if v == "true" or v == true then "on" else "off"))
  end })
  return "Bluetooth", toggle, rows, "bluetooth"
end

---------------------------------------------------------------- shape
local C = { data = {}, label = label, entry = entry, sh = sh, quote = quote, toggleBoost = tree.toggleBoost }
local V = makeViews(C)
local function tabbed(load, draw, size, tab)
  return { size = size, load = load, draw = function()
    local title, toggle, rows = draw()
    return title, toggle, rows, "noctalia msg panel-open control-center " .. tab
  end }
end
V.audio = tabbed(loadSound, sound, { 340, 430 }, "audio")
V.network = tabbed(loadWifi, wifi, { 340, 460 }, "network")
V.bluetooth = tabbed(loadBluetooth, bluetooth, { 320, 340 }, "bluetooth")

-- "tray:<key>" is the tray view with an argument.
local function view()
  local name, arg = string.match(menu.kind, "^(%a+):(.*)$")
  return V[name or menu.kind], arg
end
local layout = nil
local FILLET, ROUND = 14, 22
local grown = 0 -- how far open the shape currently is, 0..1
local from = 0

local CARD, PANEL, LINE = "surface/0.62", "surface/0.68", "on_surface/0.12"

-- The curved joints are small images in the current theme colours.
local color, ink = noctalia.getColor("surface") or "#1c1a0c", noctalia.getColor("on_surface") or "#fff7e9"
-- With `behind` (the rest of the square) the image also stands in for the sidebar card under the joint:
-- drawing the joint on top of the card would darken the shared part.
local function fillet(name, area, arc, behind)
  local file = noctalia.pluginDataDir() .. "/joint-" .. name .. "-" .. string.sub(color, 2) .. string.sub(ink, 2) .. ".svg"
  noctalia.writeFile(file, '<svg xmlns="http://www.w3.org/2000/svg" width="56" height="56" viewBox="0 0 56 56">'
    .. (if behind then '<path d="' .. behind .. '" fill="' .. color .. '" fill-opacity="0.62"/>' else "")
    .. '<path d="' .. area .. '" fill="' .. color .. '" fill-opacity="0.68"/>'
    .. '<path d="' .. arc .. '" fill="none" stroke="' .. ink .. '" stroke-opacity="0.12" stroke-width="4"/></svg>')
  return file
end
local UPPER_AREA, UPPER_ARC = "M56 0 L56 56 L0 56 A56 56 0 0 0 56 0 Z", "M0 54 A54 54 0 0 0 54 0"
local LOWER_AREA, LOWER_ARC = "M56 56 L56 0 L0 0 A56 56 0 0 1 56 56 Z", "M0 2 A54 54 0 0 1 54 56"
local UPPER = fillet("upper", UPPER_AREA, UPPER_ARC)
local LOWER = fillet("lower", LOWER_AREA, LOWER_ARC)
local UPPER_ON_CARD = fillet("upper-card", UPPER_AREA, UPPER_ARC, "M0 0 L56 0 A56 56 0 0 1 0 56 Z")
local LOWER_ON_CARD = fillet("lower-card", LOWER_AREA, LOWER_ARC, "M0 0 A56 56 0 0 1 56 56 L0 56 Z")

local function dismiss() noctalia.state.set("menuDismiss", noctalia.nowMs()) end
local function lerp(a, b, p) return a + (b - a) * p end

local function animate(start)
  from, t = start, 0
  layer.setNeedsFrameTick(true)
end

local function content()
  local v, arg = view()
  -- A view that brings its whole interface along.
  if v.tree then return { v.tree() or label("Looking…", { color = "on_surface/0.6" }) } end
  local title, toggle, rows, gear, fixed, reveal = v.draw(arg)
  if #rows == 0 then table.insert(rows, label("Looking…", { color = "on_surface/0.6" })) end
  local head = { label(title, { fontSize = 15, flexGrow = 1, maxWidth = 220 }) }
  if toggle then table.insert(head, toggle) end
  if gear then
    table.insert(head, ui.button({ key = "gear", glyph = "settings", variant = "ghost", controlSize = "sm", onClick = function()
      noctalia.runAsync(gear)
      dismiss()
    end }))
  end
  local out = { ui.row({ key = "head", gap = 8, align = "center" }, head) }
  if note then table.insert(out, ui.label({ key = "note", text = note, fontSize = 11, color = "on_surface/0.8", maxLines = 3 })) end
  if fixed then table.insert(out, fixed) end
  table.insert(out, ui.scroll({ key = "list-" .. menu.kind, flexGrow = 1, gap = 6, revealKey = reveal }, rows))
  return out
end

-- Children of one column laid anywhere: each is shifted from its place in the flow. Units are 1.1 px.
local pieces, flow
local function put(make, key, x, y, w, h, props, children)
  props.key, props.width, props.height = key, math.max(w, 0.1) / 1.1, math.max(h, 0.1) / 1.1
  props.translateX, props.translateY = x / 1.1, (y - flow) / 1.1
  flow += math.max(h, 0.1)
  table.insert(pieces, make(props, children))
end

-- Show only the part of a rounded box that falls inside a window. A translucent fill is drawn in as few pieces
-- as possible (neighbouring pieces can share a pixel row, which shows as a seam); its outline is cut separately,
-- which is how an edge loses its line where two parts join. Pass a fill, or nil for the outline alone.
local function slice(key, x1, y1, x2, y2, bx1, by1, bx2, by2, fill, radius)
  x1, y1, x2, y2 = math.floor(x1 + 0.5), math.floor(y1 + 0.5), math.floor(x2 + 0.5), math.floor(y2 + 0.5)
  if x2 - x1 < 1 or y2 - y1 < 1 then return end
  local bw, bh = (math.floor(bx2 + 0.5) - math.floor(bx1 + 0.5)) / 1.1, (math.floor(by2 + 0.5) - math.floor(by1 + 0.5)) / 1.1
  put(ui.column, key, x1, y1, x2 - x1, y2 - y1, { clip = true, align = "start" }, {
    ui.column({ key = key .. "-box", width = bw, minWidth = bw, height = bh, minHeight = bh, translateX = (math.floor(bx1 + 0.5) - x1) / 1.1,
      translateY = (math.floor(by1 + 0.5) - y1) / 1.1, radius = radius / 1.1, fill = fill or "on_surface/0", border = if fill then nil else LINE, borderWidth = if fill then 0 else 1 }, {}),
  })
end

render = function()
  if not menu or not layout or not view() then return end
  local p = math.min(t / (if closing then CLOSE else OPEN), 1)
  local e
  if closing then e = from * (1 - p) ^ 2
  elseif p >= 1 then e = 1
  else e = lerp(from, 1, 1 - math.exp(-5.5 * p) * math.cos(5.5 * p)) -- springy
  end
  grown = math.clamp(e, 0, 1)

  local k, floor, edge = layout.k, menu.sh - 10, 10 + menu.side
  local spot = nil
  local anchor = view() and view().anchor or menu.kind
  for _, s in layout.spots do if s.kind == anchor then spot = s end end
  if not spot then dismiss() return end
  local owner = layout.cards[spot.card]
  local cardTop, cardBottom = owner.y, owner.y + owner.h
  local cardRound = 17.6 * k
  local cx = spot.x + spot.w / 2
  local curve = if spot.full then cardRound else 14
  local iw = spot.w
  local left, top, bottom = spot.x, spot.y, spot.y + spot.h
  -- A tab that would leave only a sliver of the card beside, above or below it takes that edge of the card.
  if left - 10 < 6 then left = 10 end
  if top - cardTop < FILLET + 6 then top = cardTop curve = cardRound end
  if cardBottom - bottom < FILLET + 6 then bottom = cardBottom curve = cardRound end

  local v, arg = view()
  local W = v.size[1]
  local H = math.min(v.height and v.height(arg) or v.size[2], floor - 10)
  -- The panel sits level with the clicked spot, as far as the screen allows.
  local fy1 = math.clamp((top + bottom) / 2 - H / 2, 10, floor - H)
  local fy2 = fy1 + H
  -- Too close for a curved joint: run flush with the panel.
  local joinedTop, joined = top - fy1 < FILLET + 6, fy2 - bottom < FILLET + 6
  if joinedTop then top = fy1 end
  if joined then bottom = fy2 end

  local reach = math.clamp(e * 2.6, 0, 1) -- first the icon stretches to the edge
  local g = math.clamp((e - 0.12) / 0.88, 0, 1.06) -- then the panel swells out of it
  local right = lerp(cx + iw / 2, edge, reach)
  local w = W * g
  local ptop = if joinedTop then top else lerp(top, fy1, g)
  local pbottom = if joined then bottom else lerp(bottom, fy2, g)
  local open = w > 2
  local tabbed = e > 0.04

  local f = FILLET * math.clamp(g * 4, 0, 1)
  local upper = if open and not joinedTop and top - ptop >= f + 1 then math.floor(f + 0.5) else 0
  local lower = if open and not joined and pbottom - bottom >= f + 1 then math.floor(f + 0.5) else 0

  -- Joints that lie over the card replace that square of it.
  local upperOnCard = upper > 0 and top - upper >= cardTop and top <= cardBottom
  local lowerOnCard = lower > 0 and bottom >= cardTop and bottom + lower <= cardBottom

  pieces, flow = {}, 0
  put(ui.column, "away", 0, 0, menu.sw, menu.sh, { onClick = dismiss }, {})

  -- The sidebar card, leaving a hole where the tab is.
  local function card(key, x1, y1, x2, y2)
    slice(key, x1, y1, x2, y2, 10, cardTop, edge, cardBottom, CARD, cardRound)
    slice(key .. "-line", x1, y1, x2, y2, 10, cardTop, edge, cardBottom, nil, cardRound)
  end
  if tabbed then
    card("card-left", 10, cardTop, left, cardBottom)
    if upperOnCard then
      card("card-top", left, cardTop, edge, top - upper)
      card("card-top-near", left, top - upper, edge - upper, top)
    else
      card("card-top", left, cardTop, edge, top)
    end
    card("card-right", right, math.max(top, cardTop), edge, math.min(bottom, cardBottom))
    if lowerOnCard then
      card("card-bottom-near", left, bottom, edge - lower, bottom + lower)
      card("card-bottom", left, bottom + lower, edge, cardBottom)
    else
      card("card-bottom", left, bottom, edge, cardBottom)
    end
  else
    card("card-whole", 10, cardTop, edge, cardBottom)
  end

  if tabbed then
    local far = if open then edge + ROUND else right
    local near = if open then edge else right
    slice("tab", left, top, near, bottom, left, top, far, bottom, PANEL, curve)
    -- Under the joints the tab's outline gives way to their curves.
    slice("tab-line", left, top, near - upper, bottom, left, top, far, bottom, nil, curve)
  end

  if open then
    local radius = math.clamp(w / 2, 0, ROUND)
    local jt, jb = top - upper, bottom + lower
    slice("panel", edge, ptop, edge + w, pbottom, edge, ptop, edge + w, pbottom, PANEL, radius)
    local function line(key, x1, y1, x2, y2) slice(key, x1, y1, x2, y2, edge, ptop, edge + w, pbottom, nil, radius) end
    line("line-main", edge + ROUND, ptop, edge + w, pbottom)
    line("line-top", edge, ptop, edge + math.min(ROUND, w), math.max(ptop, jt))
    line("line-bottom", edge, math.min(pbottom, jb), edge + math.min(ROUND, w), pbottom)
    if upper > 0 then put(ui.image, "upper", edge - upper, math.floor(top + 0.5) - upper, upper, upper, { path = if upperOnCard then UPPER_ON_CARD else UPPER, fit = "stretch" }) end
    if lower > 0 then put(ui.image, "lower", edge - lower, math.floor(bottom + 0.5), lower, lower, { path = if lowerOnCard then LOWER_ON_CARD else LOWER, fit = "stretch" }) end
    put(ui.column, "inside", edge, ptop, w, pbottom - ptop, { clip = true, align = "start" }, {
      ui.column({ key = "body", width = W / 1.1, height = H / 1.1, padding = 14, gap = 10, translateY = (fy1 - ptop) / 1.1,
        opacity = math.clamp((g - 0.5) * 2, 0, 1) }, if g > 0.35 then content() else {}),
    })
  end

  -- The card's own contents, drawn over the surfaces exactly as the sidebar draws them.
  local bare = table.clone(owner.node)
  bare.p = table.clone(owner.node.p)
  bare.p.fill, bare.p.border, bare.p.borderWidth = nil, nil, nil
  put(ui.column, "content-" .. spot.card, 10, cardTop, menu.side, owner.h, { align = "stretch" }, { tree.build(bare, k) })

  -- Every clickable spot of the sidebar, so a click moves the menu straight there.
  for i, s in layout.spots do
    local function press()
      if s.kind == menu.kind then dismiss()
      else noctalia.state.set("ownRequest", { kind = s.kind, at = noctalia.nowMs() }) end
    end
    local trayKey = string.match(s.kind, "^tray:(.*)$")
    if trayKey then
      put(ui.column, "spot" .. i, s.x, s.y, s.w, s.h, { align = "stretch" }, { tree.trayButton(trayKey, "", press) })
    else
      put(ui.column, "spot" .. i, s.x, s.y, s.w, s.h, { onClick = press }, {})
    end
  end
  layer.render(ui.column({ flexGrow = 1, align = "start", gap = 0 }, pieces))
end

refresh = function()
  if not menu or closing then return end
  local v, arg = view()
  if v.load then v.load(arg) else render() end
end

C.render, C.dismiss, C.reload = function() render() end, dismiss, function() refresh() end
C.act = function(cmd, message) act(cmd, message) end

-- Keys arrive from the compositor shortcuts that are active while a menu with a `key` handler is open.
function onIpc(event, payload)
  if event ~= "key" or not menu or closing or not payload then return end
  local v = view()
  if v.key then v.key(payload) end
end

function onFrameTick(delta)
  t += math.min(tonumber(delta) or 16, 34)
  render()
  if t >= (if closing then CLOSE else OPEN) then
    layer.setNeedsFrameTick(false)
    if closing then noctalia.state.set("islandDone", menu.id) end
  end
end

local ticks = 0
noctalia.setUpdateInterval(1000)
function update()
  ticks += 1
  if not menu or closing or asking or note then return end
  local v = view()
  if v.live or (ticks % 3 == 0 and (menu.kind == "audio" or menu.kind == "network" or menu.kind == "bluetooth" or menu.kind == "battery" or menu.kind == "clipboard")) then refresh()
  elseif menu.kind == "calendar" then render() end
end

local watched = {}
local function follow(output)
  local key = "layout." .. output
  layout = noctalia.state.get(key)
  if watched[key] then return end
  watched[key] = true
  noctalia.state.watch(key, function(value)
    if menu and menu.output == output then layout = value render() end
  end)
end

local function begin()
  closing, data, asking, note = false, {}, nil, nil
  C.data = {}
  if V.calendar.reset then V.calendar.reset() end
  V.downloads.reset()
  V.approve.reset()
  V.approve.opening = false
  V.approve.shown = function() return menu.kind == "approve" and not closing end
  noctalia.state.set("menuHold", false)
  follow(menu.output)
  animate(0)
  render()
  refresh()
end

noctalia.state.watch("menu", function(value)
  if not value or not value.output or (menu and menu.id == value.id) then return end
  menu = value
  begin()
end)

noctalia.state.watch("menuClose", function(id)
  if closing or not menu or id ~= menu.id then return end
  closing = true
  noctalia.state.set("menuHold", false)
  animate(grown)
end)

if menu and menu.output then
  begin()
else
  noctalia.layer.hide("menu")
end
