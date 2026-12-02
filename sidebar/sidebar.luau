--!nonstrict
-- Card stacked cards. Colours are palette roles, so themes carry over.
local tree = require("./lib/tree.luau")
local N = tree.node
local FONT = "JetBrainsMono NF SemiBold"
local CARD, LINE, SOFT = "surface/0.62", "on_surface/0.12", "on_surface/0.09"
local output = layer.outputName() or ""
local S = {}
local K = 1

-- ui constructors that scale every size by this monitor's factor.
local SIZES = { width = true, height = true, radius = true, gap = true, padding = true, paddingH = true,
  paddingV = true, minWidth = true, minHeight = true, maxWidth = true, size = true, fontSize = true }
local U = {}
for _, kind in { "column", "row", "box", "image", "glyph", "label", "spacer" } do
  U[kind] = function(props, children)
    for key, value in props do
      if SIZES[key] then props[key] = math.floor(value * K + 0.5) end
    end
    return ui[kind](props, children)
  end
end

local function sh(cmd) noctalia.runAsync(cmd) end
-- Wheel and two-finger scroll. The tile is drawn as usual, with an invisible scroll view laid over it. Only
-- the empty view moves: it reports how far it was scrolled, and revealing its middle again puts it back.
local ACTIONS = {
  volume = { up = "volume-up", down = "volume-down", every = 60 },
  power = { up = "power-cycle next", down = "power-cycle prev", every = 500 },
  media = { up = "media next", down = "media previous", every = 900 },
}
-- The view has a fixed inset and a scrollbar gutter; both are pushed outside the clipped tile.
local PAD, TRAVEL, INSET_X, INSET_Y, GUTTER = 60, 14, 4, 8, 11 -- insets in logical px, UI units are 1.1 px
local scrolls = {}
local redraw

local function scrollable(id, kind, width, height, node, onClick, tip)
  local st = scrolls[id] or { rev = 0, ready = false, at = 0, reset = 0 }
  scrolls[id] = st
  local w, h, pad = math.floor(width * K + 0.5), math.floor(height * K + 0.5), math.floor(PAD * K + 0.5)
  local name = (if st.rev % 2 == 0 then "a" else "b") .. id
  local function onScroll(offset, max)
    local moved = tonumber(offset) - tonumber(max) / 2
    local now = noctalia.nowMs()
    st.moved, st.last = math.abs(moved), now
    if math.abs(moved) < 2.5 then
      st.ready = true
      return
    end
    if st.ready and math.abs(moved) >= TRAVEL then
      local action = ACTIONS[kind]
      if now - st.at >= action.every then
        st.at = now
        noctalia.runAsync("noctalia msg " .. (if moved < 0 then action.up else action.down))
      end
    elseif st.ready or now - st.reset < 120 then
      return
    end
    st.ready, st.reset, st.rev = false, now, st.rev + 1
    redraw()
  end
  return ui.column({ key = "wrap" .. id, width = w, height = h, clip = true, align = "start" }, {
    node,
    -- Laid over the tile; it takes the tile's clicks as well as the scroll.
    ui.column({ key = "shift" .. id, width = w + INSET_X * 2 / 1.1 + GUTTER, height = h + INSET_Y * 2 / 1.1,
      translateX = -INSET_X, translateY = -h * 1.1 - INSET_Y }, {
      ui.scroll({ key = "scroll" .. id, flexGrow = 1, revealKey = name, onScroll = onScroll }, {
        ui.box({ key = "head" .. id, height = pad }),
        ui.column({ key = "a" .. id, height = h }, {
          ui.column({ key = "b" .. id, height = h, width = w, onClick = onClick, tooltip = tip }, {}),
        }),
        ui.box({ key = "tail" .. id, height = pad }),
      }),
    }),
  })
end

local function R(v) return math.floor(v * K + 0.5) end

local bare = false -- set while a card's contents are drawn without its surface, during the mode change

local function card(props, children)
  if not bare then props.fill, props.radius, props.border, props.borderWidth = CARD, 16, LINE, 1 end
  return U.column(props, children)
end

local function text(value, size, extra)
  local p = { text = value, fontSize = size, fontFamily = FONT, color = "on_surface", maxLines = 1 }
  for k, v in extra or {} do p[k] = v end
  return U.label(p)
end
local function T(value, size, extra)
  local p = { text = value, fontSize = size, fontFamily = FONT, color = "on_surface", maxLines = 1 }
  for k, v in extra or {} do p[k] = v end
  return N("label", p)
end
local function surface(props, children)
  props.fill, props.radius, props.border, props.borderWidth = CARD, 16, LINE, 1
  return N("column", props, children)
end
local function compactList(list)
  local out = {}
  for _, v in list do if v then table.insert(out, v) end end
  return out
end

local function launch(app)
  return function()
    if #app.windows == 0 then
      noctalia.runAsync({ "gtk-launch", app.id })
      return
    end
    -- Repeated clicks cycle through an app's windows.
    local target = app.windows[1]
    if app.active and #app.windows > 1 then target = app.windows[#app.windows] end
    noctalia.runAsync({ "hyprctl", "dispatch", "hl.dsp.focus({ window = \"address:" .. target .. "\" })" })
  end
end

local function circle(app, size)
  local running = #app.windows > 0
  local inner
  if app.icon then
    inner = U.image({ path = app.icon, width = size * 0.5, height = size * 0.5, fit = "contain", opacity = if running then 1 else 0.55 })
  else
    inner = text(string.upper(string.sub(app.id, 1, 1)), 14)
  end
  return U.column({ key = app.id, width = size, height = size, radius = size / 2, align = "center", justify = "center",
    fill = if app.active then "on_surface/0.16" elseif running then SOFT else "on_surface/0",
    border = if running then "on_surface/0.28" else LINE, borderWidth = 1, tooltip = app.id, onClick = launch(app) }, { inner })
end

local function dot(size, i)
  return U.column({ key = "dot" .. i, width = size, height = size, align = "center", justify = "center" }, {
    U.box({ width = 4, height = 4, radius = 2, fill = "on_surface/0.3" }),
  })
end

local function dock(compact)
  local apps = S.apps or {}
  if compact then
    local list = {}
    for _, app in apps do table.insert(list, circle(app, 32)) end
    return card({ key = "dock", gap = 8, paddingV = 8, align = "center" }, list)
  end
  local rows = {}
  local count = math.max(9, math.ceil(#apps / 3) * 3)
  for first = 1, count, 3 do
    local cells = {}
    for i = first, first + 2 do
      table.insert(cells, if apps[i] then circle(apps[i], 44) else dot(44, i))
    end
    table.insert(rows, U.row({ key = "row" .. first, gap = 12, justify = "center" }, cells))
  end
  return card({ key = "dock", gap = 10, paddingV = 12 }, rows)
end

-- Every card below is plain data plus its height and clickable spots, so a menu can grow out of it.
-- Sizes are before scaling; spot positions are in scaled UI units from the card's top left (x from the middle).
local function spot(list, kind, cx, y, w, h)
  table.insert(list, { kind = kind, cx = cx, y = y, w = w, h = h })
end
local function wide(list, kind, y, h) table.insert(list, { kind = kind, full = true, y = y, h = h }) end

local function item(glyph, label, kind, tip, tint, scroll)
  local tile = N("column", { key = "item" .. tip, width = 40, height = 36, radius = 10, align = "center", justify = "center", gap = 1,
    act = kind, tooltip = tip }, compactList({
    N("glyph", { name = glyph, size = 16, color = tint or "on_surface" }),
    label and T(label, 9, { color = "on_surface/0.7" }) or false,
  }))
  if not scroll then return tile end
  return { k = "scroll", id = tip, scroll = scroll, w = 40, h = if label then 40 else 36, c = tile, act = kind, tip = tip }
end

-- Lays tiles out in one column (compact) or rows of three, recording where each one lands.
local function grid(key, tiles, kinds, compact, tileH, gap, pad)
  local spots, rows = {}, {}
  if compact then
    for i, kind in kinds do spot(spots, kind, 0, R(pad) + (i - 1) * (R(tileH) + R(gap)), R(40), R(tileH)) end
    return { key = key, h = 2 * R(pad) + #tiles * R(tileH) + (#tiles - 1) * R(gap),
      node = surface({ key = key, gap = gap, paddingV = pad, align = "center" }, tiles), spots = spots }
  end
  local count = math.ceil(#tiles / 3)
  for r = 0, count - 1 do
    local cells = {}
    for c = 1, 3 do if tiles[r * 3 + c] then table.insert(cells, tiles[r * 3 + c]) end end
    for c = 1, #cells do
      spot(spots, kinds[r * 3 + c], (c - 1 - (#cells - 1) / 2) * (R(40) + R(8)), R(pad) + r * (R(tileH) + R(gap)), R(40), R(tileH))
    end
    table.insert(rows, N("row", { key = key .. r, gap = 8, justify = "center", height = tileH }, cells))
  end
  return { key = key, h = 2 * R(pad) + count * R(tileH) + (count - 1) * R(gap),
    node = surface({ key = key, gap = gap, paddingV = pad }, rows), spots = spots }
end

local function artwork(size)
  local m = S.media
  return if m.art then N("image", { path = m.art, width = size, height = size, radius = 6, fit = "cover" })
    else N("glyph", { name = "music", size = 22, color = "on_surface" })
end

local function badge(n)
  return N("column", { key = "badge", height = 14, minWidth = 14, radius = 7, paddingH = 4, fill = "primary", align = "center", justify = "center" }, {
    T(if n > 99 then "99+" else tostring(n), 9, { color = "on_primary" }),
  })
end

-- The bell, with the number of unread notifications on its top right corner when there are any.
local function bell()
  local n = S.unread or 0
  if n == 0 then return item("bell", nil, "notifications", "Notifications") end
  -- The bell stays where it is without a badge; the badge is laid out below it and moved up onto the corner.
  return N("column", { key = "bellnew", width = 40, height = 36, radius = 10, align = "center", paddingV = 0,
    act = "notifications", tooltip = n .. " unread notifications" }, {
    N("box", { key = "top", height = 10, width = 1 }),
    N("column", { key = "glyph", height = 16, align = "center", justify = "center" }, { N("glyph", { name = "bell", size = 16, color = "on_surface" }) }),
    N("column", { key = "badge", height = 12, minWidth = 12, radius = 6, paddingH = 3, fill = "primary", align = "center", justify = "center",
      translateX = R(7), translateY = -R(19) }, { T(if n > 9 then "9+" else tostring(n), 8, { color = "on_primary" }) }),
  })
end

local function middle()
  local parts, spots, y = {}, {}, R(8)
  local function add(kind, height, node)
    table.insert(parts, N("column", { key = kind, height = height, align = "center", justify = "center" }, { node }))
    spot(spots, kind, 0, y, R(40), R(height))
    y += R(height) + R(8)
  end
  add("calendar", 46, N("column", { align = "center", act = "calendar" }, { T(os.date("%H"), 17), T(os.date("%M"), 17) }))
  add("notifications", 36, bell())
  if S.media then
    add("media", 36, { k = "scroll", id = "art", scroll = "media", w = 32, h = 32, c = N("column", {}, { artwork(32) }), act = "media", tip = S.media.title })
  end
  return { key = "middle", h = y - R(8) + R(8), node = surface({ key = "middle", gap = 8, paddingV = 8, align = "center" }, parts), spots = spots }
end

-- This monitor's workspaces: the shown one is a long pill, ones with windows are brighter dots.
local function workspaces(compact)
  local list = (S.spaces or {})[output]
  if not list or #list == 0 then return nil end
  local cells, h = {}, 0
  for _, w in list do
    local long = if w.active then 18 else 7
    local cw = if compact then 32 else long + 12
    local ch = if compact then long + 7 else 16
    h += R(ch)
    table.insert(cells, N("column", { key = "ws" .. w.id, width = cw, height = ch, align = "center", justify = "center",
      act = "ws:" .. w.id, tooltip = "Workspace " .. w.id }, {
      N("column", { key = "pill", width = if compact then 7 else long, height = if compact then long else 7, radius = 4,
        fill = if w.active then "primary" elseif w.used then "on_surface/0.65" else "on_surface/0.2" }, {}),
    }))
  end
  return { key = "spaces", h = if compact then 2 * R(6) + h else R(28),
    node = surface({ key = "spaces", paddingV = 6, align = "center", justify = "center" },
      if compact then cells else { N("row", { key = "wsrow", justify = "center", align = "center" }, cells) }), spots = {} }
end

---------------------------------------------------------------- full view's middle: weather and system
local function sky(code, day)
  if code == 0 then return if day then "sun" else "moon" end
  if code <= 3 then return "cloud" end
  if code <= 48 then return "mist" end
  if code >= 95 then return "cloud-storm" end
  if (code >= 71 and code <= 77) or code == 85 or code == 86 then return "cloud-snow" end
  return "cloud-rain"
end

local function degrees(v) return if v then string.format("%d°", math.floor(v + 0.5)) else "-" end

local function weatherCard(withDays)
  local w = S.weather
  if not w then return nil end
  local rows = {
    N("row", { key = "now", gap = 10, align = "center", justify = "center", height = 40 }, {
      N("glyph", { name = sky(w.code, w.day), size = 28, color = "on_surface" }),
      T(degrees(w.temp), 24),
    }),
    N("row", { key = "place", justify = "center", height = 14 }, { T(w.place, 10, { maxWidth = 160, color = "on_surface/0.7" }) }),
  }
  if withDays then
    local cells = {}
    for i, d in w.days do
      table.insert(cells, N("column", { key = "day" .. i, width = 31, height = 56, align = "center", justify = "center", gap = 3 }, {
        T(d.name, 9, { color = "on_surface/0.6" }),
        N("glyph", { name = sky(d.code, true), size = 14, color = "on_surface" }),
        T(degrees(d.max), 9),
        T(degrees(d.min), 9, { color = "on_surface/0.55" }),
      }))
    end
    table.insert(rows, N("row", { key = "days", justify = "center", height = 60 }, cells))
  end
  local h = if withDays then 136 else 74
  return { key = "weather", h = R(h), spots = {}, node = surface({ key = "weather", height = h, paddingV = 8, gap = 4 }, rows) }
end

local function gauge(key, glyph, value, unit, width)
  local part = math.clamp((value or 0) / 100, 0, 1)
  local bar = width - 8
  return N("column", { key = key, width = width, height = 46, justify = "center", align = "center", gap = 5 }, {
    N("row", { gap = 6, align = "center", justify = "center" }, {
      N("glyph", { name = glyph, size = 19, color = "on_surface" }),
      T(if value then string.format("%d%s", math.floor(value + 0.5), unit) else "-", 18),
    }),
    N("column", { key = "track", width = bar, height = 6, radius = 3, fill = SOFT, align = "start" }, {
      N("column", { key = "level", width = math.max(math.floor(bar * part), 6), height = 6, radius = 3,
        fill = if part >= 0.85 then "error" else "primary" }, {}),
    }),
  })
end

local function systemCard()
  local s = noctalia.systemStats()
  if not s then return nil end
  local gpu = s.gpu or {}
  return { key = "system", h = R(174), spots = {}, node = surface({ key = "system", height = 174, paddingV = 10, gap = 8, align = "center", justify = "center" }, {
    gauge("ram", "cpu-2", s.ram.usagePercent, "%", 164),
    N("row", { key = "gpu", gap = 8, justify = "center" }, {
      gauge("gpu", "device-desktop", gpu.usagePercent, "%", 78), gauge("gputemp", "temperature", gpu.tempC, "°C", 78),
    }),
    N("row", { key = "cpu", gap = 8, justify = "center" }, {
      gauge("cpu", "gauge", s.cpu.usagePercent, "%", 78), gauge("cputemp", "flame", s.cpu.tempC, "°C", 78),
    }),
  }) }
end

local watchingGpu = false -- sampled only while shown: it can keep the graphics card awake

local function clockFull()
  local spots = {}
  wide(spots, "calendar", 0, R(58))
  return { key = "clock", h = R(58), spots = spots, node = surface({ key = "clock", height = 58, justify = "center", paddingH = 12, act = "calendar" }, {
    N("row", { align = "center", gap = 4 }, {
      T(os.date("%H:%M"), 29, { fontWeight = "light" }),
      N("spacer", { flexGrow = 1 }),
      N("column", { width = 40, height = 40, radius = 8, border = LINE, borderWidth = 1, align = "center", justify = "center" }, {
        T(os.date("%a"), 11), T(os.date("%d"), 12),
      }),
    }),
  }) }
end

local function notifyFull()
  local spots = {}
  wide(spots, "notifications", 0, R(48))
  return { key = "notify", h = R(48), spots = spots, node = surface({ key = "notify", height = 48, justify = "center", paddingH = 12, act = "notifications" }, {
    N("row", { gap = 8, align = "center", justify = "center" }, compactList({
      N("glyph", { name = if (S.unread or 0) > 0 then "bell-ringing" else "bell", size = 14, color = if (S.unread or 0) > 0 then "primary" else "on_surface" }),
      T("Notifications", 11),
      (S.unread or 0) > 0 and badge(S.unread) or false,
    })),
  }) }
end

local function mediaFull()
  local m = S.media
  if not m then return nil end
  local spots = {}
  wide(spots, "media", 0, R(68))
  return { key = "media", h = R(68), spots = spots, node = surface({ key = "media", height = 68, padding = 11, justify = "center", act = "media" }, {
    N("row", { gap = 9, align = "center" }, {
      { k = "scroll", id = "art", scroll = "media", w = 46, h = 46, act = "media", tip = m.title,
        c = N("column", { width = 46, height = 46, align = "center", justify = "center" }, { artwork(46) }) },
      N("column", { gap = 2, flexGrow = 1 }, {
        T(m.title, 12, { maxWidth = 112 }),
        T(m.artist, 12, { maxWidth = 112, color = "on_surface/0.6" }),
      }),
    }),
  }) }
end

local function tray(compact)
  local list = S.tray or {}
  if #list == 0 then return nil end
  local tiles, kinds = {}, {}
  for _, entry in list do
    local inner = if entry.icon ~= "" then N("image", { path = entry.icon, width = 18, height = 18, fit = "contain" })
      else N("glyph", { name = "app-window", size = 16, color = "on_surface" })
    local kind = "tray:" .. entry.key
    table.insert(tiles, { k = "tray", id = entry.key, tip = entry.title, act = kind, w = 40, h = 34,
      c = N("column", { key = "tray" .. entry.key, width = 40, height = 34, align = "center", justify = "center" }, { inner }) })
    table.insert(kinds, kind)
  end
  return grid("tray", tiles, kinds, compact, 34, if compact then 0 else 2, if compact then 4 else 6)
end

local function plugins(compact)
  local tiles = {
    item("download", nil, "downloads", "Downloads"),
    item("device-mobile", nil, "phone", "Phone Connect"),
    item(if S.charging then "battery-charging" else "battery-3", if S.battery then S.battery .. "%" else nil,
      "battery", "Battery and power", nil, "power"),
  }
  return grid("plugins", tiles, { "downloads", "phone", "battery" }, compact, 36,
    if compact then 2 else 4, if compact then 4 else 8)
end

local function controls(compact)
  local tiles = {
    item("wifi", nil, "network", "Network"),
    item("bluetooth", nil, "bluetooth", "Bluetooth"),
    item("volume", nil, "audio", "Sound", nil, "volume"),
  }
  local kinds = { "network", "bluetooth", "audio" }
  if not compact then
    table.insert(tiles, item("apps", nil, "launcher", "Apps"))
    table.insert(tiles, item("clipboard", nil, "clipboard", "Clipboard"))
    table.insert(tiles, item("power", nil, "session", "Session", nil, "power"))
    for _, k in { "launcher", "clipboard", "session" } do table.insert(kinds, k) end
  end
  local reveal = S.reveal or {}
  if compact and reveal.output == output then
    local hidden = { launcher = { "apps", "Apps" }, clipboard = { "clipboard", "Clipboard" }, session = { "power", "Session" } }
    local info = hidden[reveal.kind]
    if info then
      table.insert(tiles, item(info[1], nil, reveal.kind, info[2]))
      table.insert(kinds, reveal.kind)
    end
  end
  return grid("controls", tiles, kinds, compact, 36, if compact then 0 else 2, if compact then 4 else 6)
end

local function handler(kind)
  local ws = string.match(kind, "^ws:(%d+)$")
  if ws then
    return function() noctalia.runAsync({ "hyprctl", "dispatch", "hl.dsp.focus({ workspace = " .. ws .. " })" }) end
  end
  return function() noctalia.state.set("ownRequest", { kind = kind, at = noctalia.nowMs() }) end
end

local function wrap(node, child)
  if node.k == "tray" then
    -- Left click runs the app's own action, right click opens its menu.
    local w, h = R(node.w), R(node.h)
    return ui.column({ key = "wrap" .. node.id, width = w, height = h, clip = true, align = "stretch" }, {
      child,
      ui.column({ key = "over" .. node.id, height = h, translateY = -h, align = "stretch" }, {
        tree.trayButton(node.id, node.tip, handler(node.act)),
      }),
    })
  end
  return scrollable(node.id, node.scroll, node.w, node.h, child, handler(node.act), node.tip)
end

---------------------------------------------------------------- change between compact and full
-- Every card travels from its old place and shape to its new one while the contents cross-fade. Compact
-- mode's single middle card splits into the clock, notification and media cards, and merges back.
local MORPH = 420 -- ms
local shown = nil -- the cards last laid out: { compact, side, cards }
local morph = nil -- { from, to, t }
local FULL_ONLY = { clock = true, notify = true, media = true }

local function lerp(a, b, p) return a + (b - a) * p end

local function find(frame, key)
  for _, c in frame.cards do if c.key == key then return c end end
  return nil
end

-- A card's contents alone, at the size they were laid out for.
local function contents(c)
  if c.apps then
    bare = true
    local node = dock(c.compact)
    bare = false
    return node
  end
  local node = table.clone(c.node)
  node.p = table.clone(c.node.p)
  node.p.fill, node.p.border, node.p.borderWidth = nil, nil, nil
  return tree.build(node, K)
end

local function drawMorph()
  local from, to = morph.from, morph.to
  local p = math.clamp(morph.t / MORPH, 0, 1)
  local e = if p >= 1 then 1 else 1 - math.exp(-6 * p) * math.cos(5 * p) * (1 - p * p) -- settles with a slight bounce
  local leaving, arriving = math.clamp(1 - p / 0.45, 0, 1), math.clamp((p - 0.28) / 0.5, 0, 1)
  local widest = math.max(from.side, to.side) / 1.1

  -- Pairs of (old card, new card); `ghost` surfaces fade because they split off or merge into another.
  local pairs_ = {}
  for _, b in to.cards do
    local a = find(from, b.key)
    if a then table.insert(pairs_, { a = a, b = b })
    elseif b.key == "middle" then table.insert(pairs_, { a = find(from, "clock"), b = b })
    elseif FULL_ONLY[b.key] and find(from, "middle") then
      table.insert(pairs_, { a = find(from, "middle"), b = b, hideOld = true, ghost = if b.key == "clock" then nil else "in" })
    else table.insert(pairs_, { b = b, ghost = "in" }) end
  end
  for _, a in from.cards do
    if not find(to, a.key) then
      if FULL_ONLY[a.key] and find(to, "middle") then
        -- The clock pairs with the middle card above; here its old contents leave with it.
        table.insert(pairs_, { a = a, b = find(to, "middle"), hideNew = true, ghost = if a.key == "clock" then "quiet" else "out" })
      elseif a.key ~= "middle" then table.insert(pairs_, { a = a, ghost = "out" }) end
    end
  end

  local pieces, flow = {}, 0
  local function put(key, x, y, w, h, props, children)
    props.key, props.width, props.height = key, w, h
    props.translateX, props.translateY = x, y - flow
    flow += h
    table.insert(pieces, ui.column(props, children))
  end
  for i, pair in pairs_ do
    local a, b = pair.a, pair.b
    local s, d = a or b, b or a
    local sw, dw = (if a then from.side else to.side) / 1.1, (if b then to.side else from.side) / 1.1
    local y, h = lerp(s.y, d.y, e), math.max(lerp(s.h, d.h, e), 1)
    local w = math.clamp(lerp(sw, dw, e), 1, widest)
    local alpha = if pair.ghost == "in" then math.clamp(p * 1.8, 0, 1) elseif pair.ghost == "out" then math.clamp(1 - p * 1.8, 0, 1)
      elseif pair.ghost == "quiet" then 0 else 1
    local id = (if a then a.key else "none") .. "-" .. (if b then b.key else "none")
    put("surface-" .. id, 0, y, w, h, { fill = CARD, radius = R(16), border = LINE, borderWidth = 1, opacity = alpha }, {})
    local function layer_(tag, c, side, opacity)
      if opacity <= 0.01 then return end
      put(tag .. id, 0, y, w, h, { clip = true, align = "start" }, {
        ui.column({ key = "in", width = side / 1.1, minWidth = side / 1.1, height = c.h, minHeight = c.h,
          translateX = (w - side / 1.1) / 2, translateY = (h - c.h) / 2, opacity = opacity, align = "stretch" }, { contents(c) }),
      })
    end
    if a and not pair.hideOld then layer_("old-", a, from.side, leaving) end
    if b and not pair.hideNew then layer_("new-", b, to.side, arriving) end
  end
  layer.render(ui.column({ gap = 0, flexGrow = 1, align = "start" }, pieces))
end

local published = nil

local function render()
  local view = S.view or {}
  local compact = view.compact == true
  K = view.k or 1
  local height = math.floor(((view.h or 1200) - 20) / 1.1)
  local gap = R(6)
  local apps = S.apps or {}
  local dockH = if compact then R(8) * 2 + #apps * R(32) + math.max(#apps - 1, 0) * R(8)
    else R(12) * 2 + math.max(3, math.ceil(#apps / 3)) * R(44) + (math.max(3, math.ceil(#apps / 3)) - 1) * R(10)
  local dockCard = { key = "dock", h = dockH, real = dock(compact), apps = true, compact = compact }

  local top = if compact then compactList({ dockCard, workspaces(true) or false })
    else compactList({ clockFull(), dockCard, workspaces(false) or false, notifyFull(), mediaFull() or false })
  local bottom = compactList({ tray(compact) or false, plugins(compact), controls(compact) })

  local y = 0
  for _, c in top do c.y = y y += c.h + gap end
  local start = height
  for i = #bottom, 1, -1 do start -= bottom[i].h bottom[i].y = start start -= gap end
  local all = table.clone(top)
  if compact then
    local m = middle()
    m.y = y + math.max(0, math.floor((bottom[1].y - gap - y - m.h) / 2))
    table.insert(all, m)
  end

  if watchingGpu == compact then
    watchingGpu = not compact
    noctalia.setGpuMonitoring(watchingGpu)
  end
  if not compact then
    -- The widgets sit in the middle of the free space; the forecast, then the weather, give way when it is short.
    local room = bottom[1].y - gap - y
    local system = systemCard()
    local middles = {}
    for _, withDays in { true, false } do
      local list = compactList({ weatherCard(withDays) or false, system or false })
      local need = -gap
      for _, c in list do need += c.h + gap end
      if need <= room then middles = list break end
    end
    if #middles == 0 and system and system.h <= room then middles = { system } end
    local need = -gap
    for _, c in middles do need += c.h + gap end
    local at = y + math.max(0, math.floor((room - need) / 2))
    for _, c in middles do c.y = at at += c.h + gap table.insert(all, c) end
  end
  for _, c in bottom do table.insert(all, c) end

  local side = view.width or 48
  local frame = { compact = compact, side = side, cards = all }
  if shown and shown.compact ~= compact then
    morph = { from = shown, to = frame, t = 0 }
    layer.setNeedsFrameTick(true)
  elseif morph then
    morph.to = frame
  end
  shown = frame
  if morph then drawMorph() return end

  local layout = { k = K, compact = compact, cards = {}, spots = {} }
  local children, at = {}, 0
  local open = S.openMenu or {}
  for _, c in all do
    local space = math.max(0, c.y - at)
    if space > 0 then table.insert(children, ui.box({ key = "space-" .. c.key, height = space })) end
    local away = open.output == output and open.card == c.key
    local inner = nil
    if not away then inner = c.real or tree.build(c.node, K, handler, wrap) end
    table.insert(children, ui.column({ key = "slot-" .. c.key, height = c.h, width = side / 1.1, align = "stretch" }, if inner then { inner } else {}))
    at += space + c.h
    if c.node then
      local py = 10 + (at - c.h) * 1.1
      layout.cards[c.key] = { y = py, h = c.h * 1.1, node = c.node }
      for _, s in c.spots do
        local w = if s.full then side else math.min(44 * K, side - 4)
        local h = s.h * 1.1
        local x = if s.full then 10 else 10 + side / 2 + s.cx * 1.1 - w / 2
        table.insert(layout.spots, { kind = s.kind, card = c.key, x = x, y = py + s.y * 1.1, w = w, h = h, full = s.full })
      end
    end
  end
  local encoded = noctalia.json.encode(layout)
  if encoded ~= published then
    published = encoded
    noctalia.state.set("layout." .. output, layout)
  end
  layer.render(ui.column({ gap = 0, flexGrow = 1, align = "start" }, children))
end

redraw = render

function onFrameTick(delta)
  if not morph then layer.setNeedsFrameTick(false) return end
  morph.t += math.min(tonumber(delta) or 16, 34)
  if morph.t < MORPH then drawMorph() return end
  morph = nil
  layer.setNeedsFrameTick(false)
  render()
end

local function watch(key, name)
  S[name] = noctalia.state.get(key)
  noctalia.state.watch(key, function(v)
    S[name] = v
    if morph and name ~= "view" then return end -- the running change picks it up when it ends
    render()
  end)
end
watch("view." .. output, "view")
for _, k in { "reveal", "openMenu", "tray", "apps", "media", "battery", "charging", "spaces", "unread", "weather" } do watch(k, k) end

noctalia.setUpdateInterval(1000)
function update()
  -- Put back a view that has not reported in yet, or was nudged too little to count.
  local now = noctalia.nowMs()
  for _, st in scrolls do
    if not st.ready or ((st.moved or 0) >= 2.5 and now - st.last > 700) then
      st.rev += 1
    end
  end
  if not morph then render() end
end
render()
