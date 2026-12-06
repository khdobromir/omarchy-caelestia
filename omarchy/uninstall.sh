#!/usr/bin/env bash
set -euo pipefail

repo="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
data="${XDG_DATA_HOME:-$HOME/.local/share}"
state="${XDG_STATE_HOME:-$HOME/.local/state}/omarchy-caelestia"
config="${XDG_CONFIG_HOME:-$HOME/.config}"
prefix="$data/omarchy-caelestia"
bindings="$config/hypr/bindings.lua"
controller="$HOME/.local/bin/omarchy-caelestia-toggle"
target="$prefix/lib/caelestia/omarchy-caelestia-toggle"
editor="$repo/omarchy/scripts/bindings.py"
export CAELESTIA_OPERATION_LOCKED=1

[[ -f "$prefix/.omarchy-caelestia-managed" && ! -L "$prefix" ]] ||
    { echo "Managed Caelestia installation not found." >&2; exit 1; }
[[ ! -L "$bindings" && -f "$bindings" ]] ||
    { echo "Expected a regular bindings file: $bindings" >&2; exit 1; }

exec 9>"$state/operation.lock"
flock -w 25 9
fixture=$(mktemp -d "$state/.uninstall.XXXXXXXX")
trap 'rm -rf -- "$fixture"' EXIT
cp -p -- "$bindings" "$fixture/bindings.lua"
python3 "$editor" remove "$fixture/bindings.lua"
luac -p "$fixture/bindings.lua"

"$target" stop
bash "$repo/omarchy/clipboard.sh" uninstall
if ! cmp -s -- "$bindings" "$fixture/bindings.lua"; then
    backup=$(mktemp "$state/backups/bindings.lua.XXXXXXXX")
    cp -p -- "$bindings" "$backup"
    python3 "$editor" remove "$bindings"
    if ! { hyprctl reload config-only | grep -Fxq ok && errors=$(hyprctl configerrors) && [[ -z "$errors" ]]; }; then
        if cmp -s -- "$bindings" "$fixture/bindings.lua"; then
            cp -p -- "$backup" "$bindings"
            hyprctl reload config-only >/dev/null || true
        fi
        echo "Hyprland failed to load bindings after removing the managed block." >&2
        exit 1
    fi
fi
if [[ -L "$controller" && $(readlink -- "$controller") == "$target" ]]; then
    rm -f -- "$controller"
fi
post_update="$prefix/lib/caelestia/omarchy-caelestia-post-update"
[[ ! -x "$post_update" ]] || "$post_update" --unregister
rm -rf -- "$prefix"
printf 'Removed Caelestia. Logs, backups and settings are in %s.\n' "$state"
