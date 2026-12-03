-- Key bindings and autostart for the Hazel shell, replacing Noctalia (and hazel.lua, which
-- drives the Noctalia plugin). Load from hyprland.lua after removing the Noctalia bindings and autostart:
--   dofile(os.getenv("HOME") .. "/gitd/hazel/hypr/hazel-shell.lua")
local mainMod = "SUPER"
local root = debug.getinfo(1, "S").source:sub(2):match("^(.*)/hypr/")
local hazel = root .. "/shell/hazel"

-- Window borders in the shell's colours, from its palette. Load this file after other colour settings.
local file = io.open(root .. "/palette/Hazel.json")
if file then
    local dark = file:read("a"):match('"dark"%s*:%s*(%b{})') or ""
    file:close()
    local function color(role)
        local hex = dark:match('"' .. role .. '"%s*:%s*"#(%x%x%x%x%x%x)"')
        return hex and "rgb(" .. hex .. ")"
    end
    local primary, secondary, surface, ink = color("mPrimary"), color("mSecondary"), color("mSurface"), color("mOnSurface")
    local on_secondary, err, on_error = color("mOnSecondary"), color("mError"), color("mOnError")
    if primary and secondary and surface and ink and on_secondary and err and on_error then
        hl.config({
            general = { col = { active_border = primary, inactive_border = surface } },
            group = {
                col = { border_active = secondary, border_inactive = surface, border_locked_active = err, border_locked_inactive = surface },
                groupbar = {
                    col = { active = secondary, inactive = surface, locked_active = err, locked_inactive = surface },
                    text_color = on_secondary, text_color_inactive = ink, text_color_locked_active = on_error, text_color_locked_inactive = ink,
                },
            },
        })
    end
end

local function menu(kind) return hl.dsp.exec_cmd(hazel .. " menu " .. kind) end
hl.bind(mainMod .. " + R", menu("launcher"))
hl.bind("SUPER_L", menu("launcher"), { release = true })
hl.bind(mainMod .. " + D", menu("network"))
hl.bind(mainMod .. " + escape", menu("session"))
hl.bind(mainMod .. " + V", menu("clipboard"))
hl.bind(mainMod .. " + W", menu("wallpaper"))
hl.bind(mainMod .. " + 0", hl.dsp.exec_cmd(hazel .. " boost"))

hl.on("hyprland.start", function() hl.exec_cmd(hazel) end)
