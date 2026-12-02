--!nonstrict
-- Cards as plain data, so the menu layer can redraw a sidebar card exactly as the sidebar does.
local M = {}
local SIZES = { width = true, height = true, radius = true, gap = true, padding = true, paddingH = true,
  paddingV = true, minWidth = true, minHeight = true, maxWidth = true, size = true, fontSize = true }

function M.node(kind, props, children)
  return { k = kind, p = props or {}, c = children }
end

-- handler(name) turns an `act` into a click callback; wrap(node, child) adds wheel actions; hover(name) turns a
-- `hover` into a pointer callback. All optional.
function M.build(node, K, handler, wrap, hover)
  if node.k == "scroll" or node.k == "tray" then
    local child = M.build(node.c, K, handler, wrap, hover)
    return if wrap then wrap(node, child) else child
  end
  local props = {}
  for key, value in node.p do
    if key ~= "act" and key ~= "hover" then props[key] = if SIZES[key] then math.floor(value * K + 0.5) else value end
  end
  if node.p.act and handler then props.onClick = handler(node.p.act) end
  if node.p.hover and hover then props.onHover = hover(node.p.hover) end
  local children = nil
  if node.c then
    children = {}
    for _, c in node.c do table.insert(children, M.build(c, K, handler, wrap, hover)) end
  end
  return ui[node.k](props, children)
end

-- A clickable layer over a tray icon: only buttons report right clicks. Invisible, as its hover fill would hide the icon.
function M.trayButton(key, tip, onMenu, onClick)
  return ui.button({ key = "press" .. key, variant = "ghost", flexGrow = 1, opacity = 0, tooltip = tip,
    onClick = onClick or function() noctalia.state.set("trayActivate", { key = key, at = noctalia.nowMs() }) end,
    onRightClick = onMenu })
end

function M.toggleBoost()
  local on = noctalia.state.get("boost")
  noctalia.runAsync({ "systemctl", "--no-ask-password", if on then "start" else "stop", "ppd-noboost.service" }, function(res)
    if res.exitCode ~= 0 then noctalia.notifyError("CPU Boost", res.stderr or "") return end
    noctalia.writeFile(noctalia.expandPath("~/.local/state/noctalia/plugins/data/local/cpu-boost/boost"), if on then "off" else "on")
    noctalia.state.set("boost", not on)
  end, 15000)
end

return M
