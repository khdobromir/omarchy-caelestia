#!/usr/bin/env bash
set -euo pipefail

repo="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
tmp="$(mktemp -d)"
trap 'rm -rf -- "$tmp"' EXIT

cmake -S "$repo" -B "$tmp/build" -DENABLE_MODULES=shell >/dev/null
cmake --install "$tmp/build" --prefix "$tmp/install" >/dev/null
test -f "$tmp/install/etc/xdg/quickshell/caelestia/shell.qml"

export HOME="$tmp/home" XDG_STATE_HOME="$tmp/state"
current="$HOME/.local/state/omarchy/current"
mkdir -p "$current/theme"
cat > "$current/theme/colors.toml" <<'TOML'
background = "#101820"
foreground = "#eeeeee"
accent = "#2478af"
red = "#ee4545"
TOML
printf 'fixture\n' > "$current/theme.name"
touch "$tmp/first.png" "$tmp/second.webm"
ln -s "$tmp/first.png" "$current/background"
"$repo/omarchy/hooks/theme-set-caelestia.sh"
palette="$XDG_STATE_HOME/omarchy-caelestia/scheme.json"
wallpaper="$XDG_STATE_HOME/omarchy-caelestia/wallpaper/path.txt"
jq -e '.name == "fixture" and .colours.primary == "2478af" and .colours.term1 == "ee4545"' "$palette" >/dev/null
test "$(<"$wallpaper")" = "$tmp/first.png"
before="$(stat -c '%i' "$palette")"
ln -sfn "$tmp/second.webm" "$current/background"
"$repo/omarchy/hooks/theme-set-caelestia.sh"
test "$(<"$wallpaper")" = "$tmp/second.webm"
test "$(stat -c '%i' "$palette")" = "$before"
printf 'background = false\n' > "$current/theme/colors.toml"
ln -sfn "$tmp/first.png" "$current/background"
if "$repo/omarchy/hooks/theme-set-caelestia.sh"; then
    echo "Expected malformed palette to fail" >&2
    exit 1
fi
test "$(stat -c '%i' "$palette")" = "$before"
test "$(<"$wallpaper")" = "$tmp/first.png"

bindings="$tmp/bindings.lua"
printf 'o.bind("SUPER + ALT + C", "Capture", "omarchy-menu toggle capture")\n' > "$bindings"
cp "$bindings" "$tmp/original"
python3 "$repo/omarchy/scripts/bindings.py" install "$bindings"
python3 "$repo/omarchy/scripts/bindings.py" install "$bindings"
test "$(grep -c 'BEGIN OMARCHY-CAELESTIA' "$bindings")" = 1
luac -p "$bindings"
printf '%s\n' '-- user edit' | tee -a "$bindings" >> "$tmp/original"
python3 "$repo/omarchy/scripts/bindings.py" remove "$bindings"
cmp "$bindings" "$tmp/original"

mkdir "$tmp/repair-bin"
cat >"$tmp/repair-bin/hyprctl" <<'STUB'
#!/usr/bin/env bash
case "$1" in
    reload) echo ok ;;
    configerrors)
        if [[ -f $REPAIR_FAIL ]] && grep -q 'BEGIN OMARCHY-CAELESTIA' "$REPAIR_BINDINGS"; then
            echo 'Rejected managed bindings'
        fi
        ;;
esac
STUB
chmod +x "$tmp/repair-bin/hyprctl"
repair() {
    REPAIR_BINDINGS="$bindings" REPAIR_FAIL="$tmp/repair-fail" PATH="$tmp/repair-bin:$PATH" \
        python3 "$repo/omarchy/scripts/bindings.py" repair "$bindings" "$tmp/repair-backups"
}
touch "$tmp/repair-fail"
if repair; then exit 1; fi
cmp "$bindings" "$tmp/original"
rm "$tmp/repair-fail"
repair
python3 "$repo/omarchy/scripts/bindings.py" check "$bindings"
sed -i 's/"Launcher"/"User override"/' "$bindings"
cp "$bindings" "$tmp/modified"
if repair; then exit 1; fi
cmp "$bindings" "$tmp/modified"

mkdir "$tmp/omarchy-caelestia"
XDG_RUNTIME_DIR="$tmp" HYPRLAND_INSTANCE_SIGNATURE=fixture lua - "$repo/omarchy/scripts/hypr-geometry.lua" <<'LUA'
local config, rules, keys = nil, {}, {}
o = { rebind = function(key, label, action, options)
    assert(not keys[key])
    keys[key] = { action = action, options = options }
end }
hl = {
    config = function(values) config = values end,
    workspace_rule = function(rule) rules[rule.workspace] = rule.gaps_out end,
}
local geometry = assert(loadfile(arg[1]))
geometry()
assert(config == nil and next(keys) == nil)
local path = os.getenv("XDG_RUNTIME_DIR") .. "/omarchy-caelestia/session"
local file = assert(io.open(path, "w"))
file:write("previous:/run/user/1000/wayland-1\n")
file:close()
geometry()
assert(config == nil and next(keys) == nil)
file = assert(io.open(path, "w"))
file:write("fixture:/run/user/1000/wayland-1\n")
file:close()
geometry()
assert(keys["XF86MonBrightnessDown"].options.repeating)
assert(keys["SHIFT + XF86MonBrightnessDown"].action:match("brightness set 1%%$"))
assert(keys["XF86AudioMute"].options.repeating == false)
for _, key in ipairs({ "PRINT", "SUPER + CTRL + ALT + C" }) do
    assert(keys[key] and keys[key].action:match("picker openFreeze"), key .. " should open Caelestia's picker")
    assert(keys[key].action:match("omarchy%-capture%-screenshot"), key .. " should fall back to Omarchy")
end
local clipboard = keys["SUPER + CTRL + V"]
assert(clipboard and clipboard.action:match("clipboard toggle") and clipboard.action:match("omarchy%.clipboard"),
    "The clipboard key should reach Caelestia with a native fallback")
local themes = keys["SUPER + SHIFT + CTRL + SPACE"]
assert(themes and themes.action:match("drawers schemes") and themes.action:match("omarchy%-menu toggle theme"),
    "The theme key should reach the Caelestia Scheme Picker with a native fallback")
assert(not themes.action:match("^%s*%["), "Hyprland parses leading brackets as window rules")
assert(config.decoration.rounding == 15 and config.decoration.rounding_power == 2)
assert(config.general.border_size == 1 and config.general.gaps_in == 5 and config.general.gaps_out == 10)
assert(rules["w[tv1]s[false]"] == 20 and rules["f[1]s[false]"] == 20)
LUA

XDG_RUNTIME_DIR="$tmp" dbus-run-session -- bash "$repo/omarchy/tests/profile.sh" "$repo" "$tmp/profile"
