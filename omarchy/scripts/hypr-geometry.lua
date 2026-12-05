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
