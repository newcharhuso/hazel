--!nonstrict
-- A hover popup beside the sidebar: a title and one line per program. The service sizes and places it.
local FONT = "JetBrainsMono NF SemiBold"

local function render(tip)
  if type(tip) ~= "table" or not tip.title then return end
  local rows = { ui.label({ key = "title", text = tip.title, fontSize = 12, fontFamily = FONT, color = "on_surface", maxLines = 1 }) }
  for i, line in tip.lines or {} do
    table.insert(rows, ui.label({ key = "line" .. i, text = line, fontSize = 11, fontFamily = FONT, color = "on_surface/0.8", maxLines = 1,
      maxWidth = 250 }))
  end
  layer.render(ui.column({ flexGrow = 1, gap = 4, padding = 10, justify = "center", radius = 12, fill = "surface/0.9",
    border = "on_surface/0.16", borderWidth = 1 }, rows))
end

noctalia.state.watch("tip", render)
render(noctalia.state.get("tip"))
-- The surface may appear after the text was published: draw again until it surely has.
noctalia.setUpdateInterval(250)
function update() render(noctalia.state.get("tip")) end
