#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/../.."
tmp=$(mktemp -d /tmp/caelestia-menu-ui.XXXXXXXX)
prefix="${CAELESTIA_TEST_PREFIX:-${XDG_DATA_HOME:-$HOME/.local/share}/omarchy-caelestia}"
stock="${OMARCHY_PATH:-/usr/share/omarchy}"
fixture="$tmp/omarchy"
icon_font=$(fc-match 'Material Symbols Rounded' -f '%{file}')
export MENU_TEST_LOG="$tmp/routes"
export HOME="$tmp/home" XDG_RUNTIME_DIR="$tmp/run"
export XDG_STATE_HOME="$HOME/.local/state" XDG_DATA_HOME="$HOME/.local/share" XDG_CONFIG_HOME="$HOME/.config" XDG_CACHE_HOME="$HOME/.cache"
export CAELESTIA_OMARCHY=1 CAELESTIA_LIB_DIR="$prefix/lib/caelestia" QS_DISABLE_CRASH_HANDLER=1
export QML_IMPORT_PATH="$prefix/lib/qt6/qml" LD_LIBRARY_PATH=/usr/lib/qt6/qml/M3Shapes
export WLR_BACKENDS=headless WLR_RENDERER=pixman WLR_LIBINPUT_NO_DEVICES=1 WLR_HEADLESS_OUTPUTS=1
export LIBGL_ALWAYS_SOFTWARE=1 LP_NUM_THREADS=2
export DBUS_SYSTEM_BUS_ADDRESS="unix:path=$tmp/no-bus" PULSE_SERVER="unix:$tmp/no-pulse" PIPEWIRE_REMOTE=no-pipewire
export PATH="$tmp/bin:$PATH" OMARCHY_PATH="$fixture"
unset DISPLAY WAYLAND_DISPLAY HYPRLAND_INSTANCE_SIGNATURE QT_QPA_PLATFORMTHEME DBUS_SESSION_BUS_ADDRESS
export XDG_DATA_DIRS=/usr/local/share:/usr/share XDG_CURRENT_DESKTOP=sway
mkdir -p "$fixture/default/omarchy" "$fixture/default/i18n/de" "$XDG_CONFIG_HOME/omarchy/extensions" "$XDG_STATE_HOME/caelestia" "$XDG_DATA_HOME/applications" "$tmp/bin"
mkdir -p "$XDG_DATA_HOME/fonts"
ln -s -- "$icon_font" "$XDG_DATA_HOME/fonts/"
install -d -m 700 "$XDG_RUNTIME_DIR"
cp "$stock"/default/omarchy/omarchy-menu.jsonc "$fixture/default/omarchy/"
printf '%s\n' 'de' >"$XDG_CONFIG_HOME/omarchy/language"
cat > "$fixture/default/i18n/de/menu.json" <<'JSON'
{"appearance":{"label":"Darstellung"},"setup":{"label":"Konfiguration"},"setup.fixture-alpha":{"label":"Unwanted Translation"}}
JSON
cat > "$XDG_CONFIG_HOME/omarchy/extensions/omarchy-menu.jsonc" <<'JSON'
{
    "setup.fixture-alpha":{"label":"Fixture Alpha","action":"test-alpha"},
    "setup.fixture-beta":{"label":"Fixture Beta","action":"test-beta","disabled":"true"}
}
JSON
cat > "$tmp/bin/omarchy-menu" <<'ADAPTER'
#!/bin/bash
printf '%s %s\n' "$@" >> "$MENU_TEST_LOG"
ADAPTER
cat > "$XDG_DATA_HOME/applications/speedometer.desktop" <<'DESKTOP'
[Desktop Entry]
Type=Application
Name=Speedometer Fixture
Exec=true
DESKTOP
chmod +x "$tmp/bin/omarchy-menu"
: >"$MENU_TEST_LOG"
printf '%s\n' 'output * mode 1920x1080@60Hz' 'xwayland disable' > "$tmp/sway.conf"
cat > "$tmp/dbus.conf" <<XML
<busconfig>
  <type>session</type>
  <listen>unix:tmpdir=$XDG_RUNTIME_DIR</listen>
  <policy context="default">
    <allow send_destination="*" eavesdrop="true"/>
    <allow eavesdrop="true"/>
    <allow own="*"/>
  </policy>
</busconfig>
XML
mapfile -t bus < <(dbus-daemon --config-file="$tmp/dbus.conf" --fork --print-address --print-pid)
export DBUS_SESSION_BUS_ADDRESS="${bus[0]}"
sway --config "$tmp/sway.conf" >"$tmp/sway.log" 2>&1 &
wm=$!
trap 'kill "${shell:-$wm}" "$wm" "${bus[1]}" 2>/dev/null || true; wait 2>/dev/null || true; printf "Evidence %s\n" "$tmp"' EXIT
for _ in {1..100}; do
    [[ ! -S "$XDG_RUNTIME_DIR/wayland-1" ]] || break
    kill -0 "$wm"
    sleep .05
done
export WAYLAND_DISPLAY=wayland-1 QT_QPA_PLATFORM=wayland
sway_socket=$(find "$XDG_RUNTIME_DIR" -maxdepth 1 -type s -name 'sway-ipc.*.sock' -print -quit)
quickshell -n -p "$PWD/shell.qml" >"$tmp/shell.log" 2>&1 &
shell=$!
ipc() { quickshell ipc --pid "$shell" call -- "$@"; }
for _ in {1..100}; do
    ipc desktop ready 2>/dev/null | grep -Fxq true && break
    kill -0 "$shell"
    sleep .08
done
shot() {
    local name=$1 expected=$2
    for _ in {1..20}; do
        sleep .25
        grim "$tmp/$name.png"
        magick "$tmp/$name.png" -crop 550x620+735+460 -colorspace gray -threshold 40% -negate -resize 180% png:- |
            tesseract stdin stdout --psm 11 >"$tmp/$name.txt" 2>/dev/null
        if rg -i -- "$expected" "$tmp/$name.txt"; then
            return 0
        fi
    done
    cat "$tmp/$name.txt" >&2
    return 1
}
type() { wtype -d 30 -s 200 "$@"; }
open() {
    ipc drawers toggle launcher
    sleep .8
    swaymsg -s "$sway_socket" -q 'seat seat0 cursor set 960 1042'
    swaymsg -s "$sway_socket" -q 'seat seat0 cursor press button1'
    swaymsg -s "$sway_socket" -q 'seat seat0 cursor release button1'
    sleep .2
}
open
type 'speedometer'
shot apps 'Speedometer Fixture'
type -M ctrl -k a -m ctrl '>omarchy'
shot categories 'Darstellung'
type ' fixture'
shot search 'Fixture Alpha'
rg -qi 'Fixture Alpha' "$tmp/search.txt"
rg -qi 'Fixture Beta' "$tmp/search.txt"
rg -qi 'Konfiguration' "$tmp/search.txt"
test ! -s "$MENU_TEST_LOG"
type -k Down -k Return
sleep .5
grep -Fx 'summon setup.fixture-alpha' "$MENU_TEST_LOG"
open
type '>omarchy fixture beta'
shot disabled '^Fixture Beta$'
test "$(wc -l < "$MENU_TEST_LOG")" = 1
type -k Return
sleep .35
grep -Fx 'summon setup' "$MENU_TEST_LOG"
open
type '>omarchy appearance.font'
shot provider 'Font'
type -k Return
sleep .35
grep -Fx 'summon appearance.font' "$MENU_TEST_LOG"
open
type '>omarchy system.suspend'
shot guard 'Suspend'
type -k Return
sleep .35
grep -Fx 'summon system' "$MENU_TEST_LOG"
kill "$shell"
wait "$shell" || true
export CAELESTIA_OMARCHY=0
quickshell -n -p "$PWD/shell.qml" >"$tmp/standalone.log" 2>&1 &
shell=$!
for _ in {1..100}; do
    ipc drawers list 2>/dev/null | grep -Fxq launcher && break
    kill -0 "$shell"
    sleep .08
done
open
type '>omarchy'
shot standalone 'No results'
test "$(wc -l < "$MENU_TEST_LOG")" = 4
echo 'Rendered category, app search, localized labels, extension search, keyboard navigation, provider and guard handoff verified'
