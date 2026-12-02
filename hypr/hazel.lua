-- Hazel's key bindings and layer rules for Hyprland's Lua config.
-- Load from hyprland.lua, e.g. dofile(os.getenv("HOME") .. "/gitd/hazel/hypr/hazel.lua")
local mainMod = "SUPER"

local function sidebarMenu(kind) return "noctalia msg plugin local/hazel-sidebar:state all menu " .. kind end
hl.bind(mainMod .. " + R", hl.dsp.exec_cmd(sidebarMenu("launcher")))
hl.bind("SUPER_L", hl.dsp.exec_cmd(sidebarMenu("launcher")), { release = true })
hl.bind(mainMod .. " + escape", hl.dsp.exec_cmd(sidebarMenu("session")))
hl.bind(mainMod .. " + V", hl.dsp.exec_cmd("noctalia msg plugin local/hazel-sidebar:state all menu clipboard"))
-- Keys of the open clipboard menu; the sidebar enters and leaves this submap. Escape always gets you out.
hl.define_submap("hazelclip", function()
	local function key(name) return hl.dsp.exec_cmd("noctalia msg plugin local/hazel-sidebar:menu all key " .. name) end
	hl.bind("up", key("up"), { repeating = true })
	hl.bind("down", key("down"), { repeating = true })
	hl.bind("return", key("enter"))
	hl.bind("KP_Enter", key("enter"))
	local function close()
		hl.dispatch(hl.dsp.submap("reset"))
		hl.exec_cmd("noctalia msg plugin local/hazel-sidebar:state all menu clipboard")
	end
	hl.bind("escape", close)
	hl.bind(mainMod .. " + V", close)
end)
-- Keys of the sidebar's app launcher (typing goes to its search field) and of its session menu.
local function leaveMenu(kind)
	return function()
		hl.dispatch(hl.dsp.submap("reset"))
		hl.exec_cmd(sidebarMenu(kind))
	end
end
hl.define_submap("hazelmenu", function()
	local function key(name) return hl.dsp.exec_cmd("noctalia msg plugin local/hazel-sidebar:menu all key " .. name) end
	hl.bind("up", key("up"), { repeating = true })
	hl.bind("down", key("down"), { repeating = true })
	hl.bind("return", key("enter"))
	hl.bind("KP_Enter", key("enter"))
	hl.bind("escape", leaveMenu("launcher"))
	hl.bind(mainMod .. " + R", leaveMenu("launcher"))
	hl.bind("SUPER_L", leaveMenu("launcher"), { release = true })
end)
hl.define_submap("hazelsession", function()
	hl.bind("escape", leaveMenu("session"))
	hl.bind(mainMod .. " + escape", leaveMenu("session"))
end)
-- Keys of the download approval prompt shown by the sidebar (Enter download, Tab complete folder, Esc later).
hl.define_submap("hazelprompt", function()
	local function key(name) return hl.dsp.exec_cmd("noctalia msg plugin local/hazel-sidebar:menu all key " .. name) end
	hl.bind("return", key("enter"))
	hl.bind("KP_Enter", key("enter"))
	hl.bind("tab", key("tab"))
	hl.bind("escape", function()
		hl.dispatch(hl.dsp.submap("reset"))
		hl.exec_cmd("noctalia msg plugin local/hazel-sidebar:state all menu approve")
	end)
end)

-- Blur behind the translucent cards; no compositor animation on the sidebar's own surfaces.
hl.layer_rule({ match = { namespace = "^noctalia-plugin:local/hazel-sidebar:.*" }, blur = true, ignore_alpha = 0.2 })
hl.layer_rule({ match = { namespace = "^noctalia-plugin:local/hazel-sidebar:(menu|traymenu|slot[0-9])$" }, no_anim = true })
