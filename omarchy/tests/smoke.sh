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
