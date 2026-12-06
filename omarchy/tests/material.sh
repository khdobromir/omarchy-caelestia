#!/usr/bin/env bash
set -euo pipefail

repo="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
tmp=$(mktemp -d)
trap 'rm -rf -- "$tmp"' EXIT

export HOME="$tmp/home" XDG_STATE_HOME="$tmp/state" XDG_CACHE_HOME="$tmp/cache"
export PATH="$tmp/bin:$PATH" MATERIAL_TEST_LOG="$tmp/actions"
current="$HOME/.local/state/omarchy/current"
export MATERIAL_TEST_CURRENT="$current"
themes="$HOME/.config/omarchy/themes"
mkdir -p "$current/theme" "$themes/Existing" "$tmp/bin"
printf 'original\n' >"$current/theme.name"
printf 'keep\n' >"$themes/Existing/marker"
printf '%s\n' "$tmp/original.png" >"$tmp/expected-wallpaper"
magick -size 40x40 xc:purple "$tmp/original.png"
magick -size 40x40 xc:green "$tmp/second.png"
magick "$tmp/second.png" "$tmp/second.webp"
ln -s "$tmp/original.png" "$current/background"
touch "$tmp/loop.mp4" "$MATERIAL_TEST_LOG"
cat >"$tmp/bin/omarchy" <<'STUB'
#!/usr/bin/env bash
case "$1 $2 $3" in
    'theme set '*)
        printf 'set:%s:%s\n' "$3" "${OMARCHY_THEME_SKIP_BACKGROUND:-}" >>"$MATERIAL_TEST_LOG"
        if [[ $3 != original ]]; then
            cp -- "$HOME/.config/omarchy/themes/$3/colors.toml" "$MATERIAL_TEST_CURRENT/theme/"
            cp -- "$HOME/.config/omarchy/themes/$3/caelestia-material.json" "$MATERIAL_TEST_CURRENT/theme/"
        fi
        printf '%s\n' "$3" >"$MATERIAL_TEST_CURRENT/theme.name"
        [[ $3 != Broken ]]
        ;;
    'theme bg set')
        printf 'wall:%s\n' "$4" >>"$MATERIAL_TEST_LOG"
        ln -sfn -- "$4" "$MATERIAL_TEST_CURRENT/background"
        ;;
    *) exit 1 ;;
esac
STUB
chmod +x "$tmp/bin/omarchy"
material() {
    "${CAELESTIA_MATERIAL_PYTHON:-python3}" -B "$repo/omarchy/material/material-theme.py" "$@"
}
material check
dark=$(material preview "$tmp/original.png" --mode dark --variant vibrant)
light=$(material preview "$tmp/original.png" --mode light --variant vibrant)
alternate=$(material preview "$tmp/second.png" --mode dark --variant monochrome)
jq -e '.mode == "dark" and .variant == "vibrant" and (.colours | length >= 60)' <<<"$dark" >/dev/null
test "$(jq -r '.colours.surface' <<<"$dark")" != "$(jq -r '.colours.surface' <<<"$light")"
test "$(jq -r '.colours.primary' <<<"$alternate")" != "$(jq -r '.colours.primary' <<<"$dark")"
test "$(material preview "$tmp/original.png" --mode dark --variant vibrant)" = "$dark"
material preview "$tmp/second.webp" | jq -e '.colours.primary' >/dev/null
printf '%s\n' "$light" "$dark" | python3 -c '
import json, sys

def luminance(rgb):
    channels = [int(rgb[i:i+2], 16) / 255 for i in (0, 2, 4)]
    linear = [v / 12.92 if v <= .04045 else ((v + .055) / 1.055) ** 2.4 for v in channels]
    return sum(v * w for v, w in zip(linear, (.2126, .7152, .0722)))

for line in sys.stdin:
    colours = json.loads(line)["colours"]
    for foreground, background in [("onPrimary", "primary"), ("onSurface", "surface")]:
        levels = sorted(luminance(colours[role]) for role in (foreground, background))
        assert (levels[1] + .05) / (levels[0] + .05) >= 4.5, (foreground, background)
'
test -z "$(cat "$MATERIAL_TEST_LOG")"
test "$(cat "$current/theme.name")" = original

material save "$tmp/original.png" --name "My palette"
test -f "$themes/My palette/colors.toml"
jq -e '.colours.onPrimary and .colours.term15' "$themes/My palette/caelestia-material.json" >/dev/null
if material save "$tmp/original.png" --name Existing; then exit 1; fi
test "$(cat "$themes/Existing/marker")" = keep
if material apply "$tmp/original.png" --name Broken; then exit 1; fi
test "$(cat "$current/theme.name")" = original
if material preview "$tmp/expected-wallpaper"; then exit 1; fi

material auto-enable --mode light --variant fidelity
automatic=$(cat "$current/theme.name")
test "$automatic" != original
test -f "$themes/$automatic/colors.toml"
test "$(readlink "$current/background")" = "$tmp/original.png"
before=$(wc -l <"$MATERIAL_TEST_LOG")
material auto-refresh
test "$(wc -l <"$MATERIAL_TEST_LOG")" = "$before"
ln -sfn "$tmp/second.png" "$current/background"
material auto-refresh
test "$(cat "$current/theme.name")" = "$automatic"
test "$(wc -l <"$MATERIAL_TEST_LOG")" = "$((before + 1))"
ln -sfn "$tmp/loop.mp4" "$current/background"
material auto-refresh
jq -e '.seed == "6750a4"' "$themes/$automatic/caelestia-material.json" >/dev/null
material auto-disable
test "$(cat "$current/theme.name")" = original
test "$(readlink "$current/background")" = "$tmp/loop.mp4"
material apply "$tmp/second.png" --name "Orange fixture" --wallpaper
test "$(cat "$current/theme.name")" = 'Orange fixture'
test "$(readlink "$current/background")" = "$tmp/second.png"
"$repo/omarchy/hooks/theme-set-caelestia.sh"
jq -e '.name == "Orange fixture" and .variant == "tonalspot" and .colours.primaryFixed' "$XDG_STATE_HOME/omarchy-caelestia/scheme.json" >/dev/null
echo 'Material variants, caching, named themes, collision, rollback, automatic updates and video seed verified'
