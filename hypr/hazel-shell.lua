-- Key bindings and autostart for the Hazel shell. Load from hyprland.lua (install.sh offers to add this):
--   dofile("/path/to/hazel/hypr/hazel-shell.lua")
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

-- With "Windows follow the theme" on, the sidebar writes the theme's borders, corners, shadow and gaps here
-- (see shell/core/Compositor.qml). Loaded after the colours above and your own settings, so it wins.
local themed = (os.getenv("XDG_STATE_HOME") or os.getenv("HOME") .. "/.local/state") .. "/hazel/hyprland.lua"
pcall(dofile, themed) -- absent until the sidebar first writes it

-- The compositor's blur behind the desktop widgets. Their surfaces cover the screen, so only what is painted counts.
hl.layer_rule({ name = "hazel-widgets-blur", match = { namespace = "^hazel-(widget|desktop-menu)$" }, blur = true, ignore_alpha = 0.15 })

local function menu(kind) return hl.dsp.exec_cmd(hazel .. " menu " .. kind) end
hl.bind(mainMod .. " + R", menu("launcher"))
hl.bind(mainMod .. " + D", menu("control"))
hl.bind(mainMod .. " + escape", menu("session"))
hl.bind(mainMod .. " + V", menu("clipboard"))
hl.bind(mainMod .. " + W", menu("wallpaper"))
hl.bind(mainMod .. " + ALT + B", hl.dsp.exec_cmd(hazel .. " restart"))
-- The window switcher: hold Super and press Tab to step on (with Shift, back); letting go of Super picks the window.
-- Tapping Super alone opens the launcher, so its release goes to the switcher, which opens the launcher when it
-- was not in use.
hl.bind(mainMod .. " + Tab", hl.dsp.exec_cmd(hazel .. " switcher next"))
hl.bind(mainMod .. " + SHIFT + Tab", hl.dsp.exec_cmd(hazel .. " switcher prev"))
hl.bind("SUPER_L", hl.dsp.exec_cmd(hazel .. " switcher release"), { release = true })
-- Hyprland shadows a bind on a key that is still held when another bind fires, so letting go of Super after Super+Tab
-- would reach neither bind above. A release marked transparent is not shadowed; non_consuming lets the application
-- see Super come up too, so none thinks it is still held.
hl.bind("SUPER + Super_L", hl.dsp.exec_cmd(hazel .. " switcher commit"), { release = true, transparent = true, non_consuming = true })
-- Three fingers on the touchpad, left and right: the workspace before or after, on the same screen (the default
-- `m` prefix looks only at the workspaces of the monitor the pointer is on). No new workspace past the last one.
hl.gesture({ fingers = 3, direction = "horizontal", action = "workspace" })
hl.config({ gestures = { workspace_swipe_use_r = false, workspace_swipe_create_new = false } })
-- Three fingers up or down: the focus goes to the next or the previous screen.
hl.gesture({ fingers = 3, direction = "up", action = function() hl.dispatch(hl.dsp.focus({ monitor = "+1" })) end })
hl.gesture({ fingers = 3, direction = "down", action = function() hl.dispatch(hl.dsp.focus({ monitor = "-1" })) end })
hl.bind(mainMod .. " + 0", hl.dsp.exec_cmd(hazel .. " boost"))

hl.on("hyprland.start", function()
    hl.exec_cmd(hazel)
    -- The lock screen and clipboard services, for sessions that don't start them through hyprland-session.target.
    -- Where they are not installed this does nothing.
    hl.exec_cmd("dbus-update-activation-environment --systemd WAYLAND_DISPLAY HYPRLAND_INSTANCE_SIGNATURE XDG_CURRENT_DESKTOP; "
        .. "for unit in hazel-lock hazel-clipboard; do systemctl --user start $unit.service; done")
end)
