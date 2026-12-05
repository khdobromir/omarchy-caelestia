#!/usr/bin/env bash
# Run by smoke.sh on a private session bus, with the desktop commands isolated.
set -euo pipefail

repo=$1
fixture=$2
export XDG_DATA_HOME="$fixture/data" XDG_RUNTIME_DIR="$fixture/run"
export OMARCHY_PATH="$fixture/omarchy"
export HYPRLAND_INSTANCE_SIGNATURE=fixture WAYLAND_DISPLAY=wayland-fixture
export PATH="$fixture/bin:$PATH"
lib="$XDG_DATA_HOME/omarchy-caelestia/lib/caelestia"
controller="$lib/omarchy-caelestia-toggle"
shell="$XDG_DATA_HOME/omarchy-caelestia/etc/xdg/quickshell/caelestia/shell.qml"
mkdir -p "$fixture/bin" "$lib" "${shell%/*}" "$XDG_RUNTIME_DIR" "$HOME/.local/state/omarchy/toggles"
touch "$shell"
bus_path=${DBUS_SESSION_BUS_ADDRESS#unix:path=}
ln -s "${bus_path%%,*}" "$XDG_RUNTIME_DIR/$WAYLAND_DISPLAY"
cp "$repo/omarchy/scripts/caelestia-toggle.sh" "$controller"
cp "$repo/omarchy/scripts/hypr-geometry.lua" "$lib"
cat > "$fixture/bin/omarchy" <<'STUB'
#!/usr/bin/env bash
set -eu
case "$1 $2" in
    "restart shell")
        kill "$(<"$XDG_RUNTIME_DIR/omarchy.pid")"
        touch "$XDG_RUNTIME_DIR/restarted"
        # The native restart waits for a new notification server before returning.
        for ((i=0; i<50; i++)); do
            [[ -f "$XDG_RUNTIME_DIR/omarchy-caelestia/pid" ]] && exit 0
            sleep .1
        done
        exit 1 ;;
    "plugin list")
        for id in omarchy.dock omarchy.notifications; do
            jq -cn --arg id "$id" --argjson enabled "$(test -e "$XDG_RUNTIME_DIR/$id" && echo true || echo false)" '{ $id, $enabled }'
        done | jq -s .
        ;;
    "plugin enable") touch "$XDG_RUNTIME_DIR/$3" ;;
    "plugin disable") rm "$XDG_RUNTIME_DIR/$3" ;;
    "toggle bar")
        flag="$HOME/.local/state/omarchy/toggles/bar-off"
        if [[ $3 == on ]]; then touch "$flag"; else rm -f "$flag"; fi ;;
    *) exit 1 ;;
esac
STUB
cat > "$fixture/bin/quickshell" <<'STUB'
#!/usr/bin/env bash
set -eu
pidfile="$XDG_RUNTIME_DIR/omarchy-caelestia/pid"
case "$1" in
    list)
        if [[ $* == *"$OMARCHY_PATH/shell"* ]]; then
            jq -cn --argjson pid "$(<"$XDG_RUNTIME_DIR/omarchy.pid")" '[{$pid}]'
            exit
        fi
        if [[ -s "$pidfile" ]] && kill -0 "$(<"$pidfile")" 2>/dev/null; then
            jq -cn --arg path "$XDG_DATA_HOME/omarchy-caelestia/etc/xdg/quickshell/caelestia/shell.qml" --argjson pid "$(<"$pidfile")" '[{config_path:$path,$pid}]'
        else echo '[]'; fi ;;
    ipc) echo true ;;
    kill) kill "$3" ;;
    -n)
        if [[ -f "$XDG_RUNTIME_DIR/wrong-owner" ]]; then
            # A different process owns the name even though desktop IPC is ready.
            timeout 2s fixture-owner || true
        else
            exec fixture-owner
        fi ;;
    *) exit 1 ;;
esac
STUB
cat > "$fixture/bin/fixture-owner" <<'STUB'
#!/usr/bin/python3
from gi.repository import Gio, GLib
Gio.bus_own_name(Gio.BusType.SESSION, "org.freedesktop.Notifications", Gio.BusNameOwnerFlags.NONE)
GLib.MainLoop().run()
STUB
cat > "$fixture/bin/hyprctl" <<'STUB'
#!/usr/bin/env bash
if [[ $1 == reload ]]; then echo ok; fi
STUB
cat > "$fixture/bin/omarchy-shell" <<'STUB'
#!/usr/bin/env bash
if [[ $1 == lock ]]; then
    echo '{"locked":false,"requested":false,"pending":false,"sessionLocked":false,"secure":false}'
else echo ok; fi
STUB
cat > "$fixture/bin/omarchy-hyprland-session-locked" <<'STUB'
#!/bin/sh
test -f "$XDG_RUNTIME_DIR/locked"
STUB
chmod +x "$fixture/bin/"*
dock="$XDG_RUNTIME_DIR/omarchy.dock"
notifications="$XDG_RUNTIME_DIR/omarchy.notifications"
touch "$dock" "$notifications"
trap '"$controller" stop >/dev/null || true' EXIT

"$controller" on
[[ ! -e "$dock" && ! -e "$notifications" ]] || { echo "Omarchy plugins still enabled" >&2; exit 1; }
"$controller" off
[[ -f "$dock" && -f "$notifications" ]]
rm "$dock"
"$controller" on
[[ ! -e "$dock" && ! -e "$notifications" ]]
kill -KILL "$(<"$XDG_RUNTIME_DIR/omarchy-caelestia/pid")"
flock -w 5 "$XDG_RUNTIME_DIR/omarchy-caelestia/supervisor.lock" true
[[ ! -e "$dock" && -f "$notifications" ]]
touch "$XDG_RUNTIME_DIR/wrong-owner"
if "$controller" on; then echo "Accepted the wrong D-Bus owner" >&2; exit 1; fi
[[ ! -e "$dock" && -f "$notifications" ]]

rm "$XDG_RUNTIME_DIR/wrong-owner"
fixture-owner &
native=$!
echo "$native" > "$XDG_RUNTIME_DIR/omarchy.pid"
trap 'kill "$native" 2>/dev/null || true; "$controller" stop >/dev/null || true' EXIT
for ((i=0; i<50; i++)); do
    owner=$(busctl --user call org.freedesktop.DBus /org/freedesktop/DBus org.freedesktop.DBus GetConnectionUnixProcessID s org.freedesktop.Notifications 2>/dev/null) || owner=
    [[ $owner == "u $native" ]] && break
    sleep .05
done
[[ $owner == "u $native" ]]
touch "$XDG_RUNTIME_DIR/locked"
if "$controller" on; then echo "Restarted a locked desktop" >&2; exit 1; fi
[[ ! -e "$XDG_RUNTIME_DIR/restarted" && -f "$notifications" ]]
rm "$XDG_RUNTIME_DIR/locked"
"$controller" on
[[ -e "$XDG_RUNTIME_DIR/restarted" && ! -e "$notifications" ]]
"$controller" off
[[ ! -e "$dock" && -f "$notifications" ]]
