local runtime = os.getenv("XDG_RUNTIME_DIR")
local instance = os.getenv("HYPRLAND_INSTANCE_SIGNATURE")
local session = runtime and instance and io.open(runtime .. "/omarchy-caelestia/session", "r")
if not session then return end

local owner = session:read("*l")
session:close()
if not owner or owner:match("^([^:]+):") ~= instance then return end

hl.config({
    decoration = { rounding = 15, rounding_power = 2 },
    general = { border_size = 1, gaps_in = 5, gaps_out = 10 },
})

hl.workspace_rule({ workspace = "w[tv1]s[false]", gaps_out = 20 })
hl.workspace_rule({ workspace = "f[1]s[false]", gaps_out = 20 })

local ipc = 'quickshell ipc -p "${XDG_DATA_HOME:-$HOME/.local/share}/omarchy-caelestia/etc/xdg/quickshell/caelestia/shell.qml" call -- '
o.rebind("SUPER + SHIFT + ALT + comma", "Notification history", ipc .. "drawers toggle sidebar")
o.rebind("SUPER + SHIFT + comma", "Clear notifications", ipc .. "notifs clear")
o.rebind("SUPER + CTRL + ALT + comma", "Toggle do not disturb", ipc .. "notifs toggleDnd")

local screenshot = 'command -v grim >/dev/null && command -v omasnap >/dev/null && ' .. ipc .. 'picker openFreeze || omarchy-capture-screenshot'
o.rebind("PRINT", "Screenshot", screenshot)
o.rebind("SUPER + CTRL + ALT + C", "Screenshot", screenshot)
o.rebind("SUPER + CTRL + V", "Clipboard manager", ipc .. "clipboard toggle || omarchy-shell shell toggle omarchy.clipboard")
o.rebind("SUPER + SHIFT + CTRL + SPACE", "Theme menu",
    'test "$(timeout 2s ' .. ipc .. 'drawers schemes)" = true || omarchy-menu toggle theme')

local function media(keys, label, action, repeating)
    o.rebind(keys, label, ipc .. action, { locked = true, repeating = repeating })
end

media("XF86AudioRaiseVolume", "Volume up", "audio adjustVolume 0.05", true)
media("XF86AudioLowerVolume", "Volume down", "audio adjustVolume -0.05", true)
media("ALT + XF86AudioRaiseVolume", "Volume up precise", "audio adjustVolume 0.01", true)
media("ALT + XF86AudioLowerVolume", "Volume down precise", "audio adjustVolume -0.01", true)
media("XF86AudioMute", "Mute", "audio toggleMute", false)
media("XF86AudioMicMute", "Mute microphone", "audio toggleMicMute", false)
media("XF86MonBrightnessUp", "Brightness up", "brightness step true false", true)
media("XF86MonBrightnessDown", "Brightness down", "brightness step false false", true)
media("ALT + XF86MonBrightnessUp", "Brightness up precise", "brightness step true true", true)
media("ALT + XF86MonBrightnessDown", "Brightness down precise", "brightness step false true", true)
media("SHIFT + XF86MonBrightnessUp", "Brightness maximum", "brightness set 100%", true)
media("SHIFT + XF86MonBrightnessDown", "Brightness minimum", "brightness set 1%", true)
