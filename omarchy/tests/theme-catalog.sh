#!/usr/bin/env bash
set -euo pipefail

repo="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
tmp=$(mktemp -d)
trap 'rm -rf -- "$tmp"' EXIT

export HOME="$tmp/home" XDG_STATE_HOME="$tmp/state" OMARCHY_PATH="$tmp/omarchy"
export PATH="$tmp/bin:$PATH"
stock="$OMARCHY_PATH/themes"
custom="$HOME/.config/omarchy/themes"
mkdir -p "$tmp/bin" "$stock/stock" "$custom/stock" "$custom/Custom Theme" "$custom/legacy"
cat >"$tmp/bin/omarchy" <<'STUB'
#!/usr/bin/env bash
[[ $* == 'theme list --folders' ]] || exit 1
printf '%s\n' 'stock' 'Custom Theme' 'legacy' 'missing' '../unsafe'
STUB
cat >"$tmp/bin/omarchy-theme-colors-from-alacritty" <<'STUB'
#!/usr/bin/env bash
[[ $1 == "${TMPDIR:-/tmp}"/caelestia-theme.* && -f $1/alacritty.toml ]] || exit 1
printf 'background = "#101820"\nforeground = "#eeeeee"\naccent = "#2478af"\n' >"$1/colors.toml"
STUB
chmod +x "$tmp/bin/"*
printf 'background = "#101820"\nforeground = "#eeeeee"\naccent = "#2478af"\n' >"$stock/stock/colors.toml"
printf 'background = "#ffffff"\nforeground = "#111111"\naccent = "#8833aa"\n' >"$custom/stock/colors.toml"
printf 'background = "#101820"\nforeground = "#eeeeee"\naccent = "#fab123"\n' >"$custom/Custom Theme/colors.toml"
printf '[colors.primary]\nbackground = "#101820"\n' >"$custom/legacy/alacritty.toml"

catalog=$("$repo/omarchy/hooks/theme-set-caelestia.sh" --catalog)
jq -e '
    length == 4 and
    any(.[]; .name == "stock" and .mode == "light" and .colours.primary == "8833aa") and
    any(.[]; .name == "Custom Theme" and .displayName == "Custom Theme" and .colours.primary == "fab123") and
    any(.[]; .name == "legacy" and .colours.primary == "2478af") and
    any(.[]; .name == "missing" and .colours == null)
' <<<"$catalog" >/dev/null
test ! -f "$custom/legacy/colors.toml"
test ! -e "$XDG_STATE_HOME"
echo 'Omarchy theme catalogue, user precedence, exact IDs, legacy palette and read-only previews verified'
