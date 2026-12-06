#!/usr/bin/env bash
set -euo pipefail

repo="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
data="${XDG_DATA_HOME:-$HOME/.local/share}"
state="${XDG_STATE_HOME:-$HOME/.local/state}/omarchy-caelestia"
config="${XDG_CONFIG_HOME:-$HOME/.config}"
prefix="$data/omarchy-caelestia"
previous="$data/omarchy-caelestia.previous"
bindings="$config/hypr/bindings.lua"
controller="$HOME/.local/bin/omarchy-caelestia-toggle"
target="$prefix/lib/caelestia/omarchy-caelestia-toggle"
editor="$repo/omarchy/scripts/bindings.py"
export CAELESTIA_OPERATION_LOCKED=1

die() { printf '%s\n' "$*" >&2; exit 1; }

skip_deps=0
update=0
for arg in "$@"; do
    case "$arg" in
        --skip-deps) skip_deps=1 ;;
        --update) update=1 ;;
        *) die "Unknown option: $arg" ;;
    esac
done

(( skip_deps )) || "$repo/omarchy/scripts/install-dependencies.sh"
[[ -n ${WAYLAND_DISPLAY:-} && -n ${HYPRLAND_INSTANCE_SIGNATURE:-} ]] ||
    die "Run this command inside the Hyprland session."
mkdir -p -- "$data" "$state/backups" "$(dirname "$controller")"
exec 9>"$state/operation.lock"
flock -w 25 9

[[ -f "$bindings" && ! -L "$bindings" ]] || die "Expected a regular bindings file: $bindings"
[[ ! -L "$prefix" ]] || die "Unexpected installation symlink: $prefix"
if [[ -e "$prefix" ]]; then
    [[ -f "$prefix/.omarchy-caelestia-managed" ]] ||
        die "Remove the previous installer version before migrating: $prefix"
elif (( update )); then
    die "Caelestia is not installed."
fi
[[ ! -e "$previous" && ! -L "$previous" ]] || die "An interrupted update left $previous."
if [[ -L "$controller" ]]; then
    [[ $(readlink -- "$controller") == "$target" ]] || die "Controller path belongs to another installation."
elif [[ -e "$controller" ]]; then
    die "Controller path already exists: $controller"
fi
staging=$(mktemp -d "$data/.omarchy-caelestia.XXXXXXXX")
swapped=0
old_moved=0
linked=0
bindings_changed=0
disabled_created=0
was_running=0
old_stopped=0
backup=
rollback() {
    local rc=$?
    if (( rc != 0 )); then
        printf '%s\n' "Installation failed. Restoring the previous installation." >&2
        if (( swapped )); then
            if ! "$target" stop; then
                printf 'New installation retained at %s for recovery.\n' "$prefix" >&2
                rm -rf -- "$staging"
                return
            fi
            rm -rf -- "$prefix"
        fi
        if (( old_moved )) && ! mv -- "$previous" "$prefix"; then
            printf 'Previous installation remains at %s.\n' "$previous" >&2
        fi
        (( ! linked )) || rm -f -- "$controller"
        (( ! disabled_created )) || rm -f -- "$state/disabled"
        if (( bindings_changed )); then
            if cmp -s -- "$bindings" "$staging/expected-bindings"; then
                cp -p -- "$backup" "$bindings"
            else
                python3 "$editor" remove "$bindings" || true
            fi
            hyprctl reload config-only >/dev/null || true
        fi
        (( ! was_running || ! old_stopped )) || "$target" on || true
    fi
    rm -rf -- "$staging"
}
trap rollback EXIT
trap 'exit 130' INT
trap 'exit 143' TERM HUP

build="$repo/build/omarchy"
source_repo="${CAELESTIA_INSTALL_SOURCE:-$repo}"
revision="${CAELESTIA_INSTALL_REVISION:-$(git -C "$repo" rev-parse --verify HEAD)}"
cmake -S "$repo" -B "$build" -G Ninja -DCMAKE_BUILD_TYPE=Release \
    -DGIT_REVISION="$revision" \
    -DENABLE_MODULES='extras;plugin;shell' -DINSTALL_LIBDIR=lib/caelestia \
    -DINSTALL_QMLDIR=lib/qt6/qml -DINSTALL_QSCONFDIR=etc/xdg/quickshell/caelestia
cmake --build "$build" --parallel "${CMAKE_BUILD_PARALLEL_LEVEL:-4}"
release="$staging/release"
cmake --install "$build" --prefix "$release"

lib="$release/lib/caelestia"
[[ -f "$release/etc/xdg/quickshell/caelestia/shell.qml" &&
   -x "$lib/version" && -d "$release/lib/qt6/qml/Caelestia" ]] || die "Staged build is incomplete."
install -m 755 "$repo/omarchy/scripts/caelestia-toggle.sh" "$lib/omarchy-caelestia-toggle"
install -m 755 "$repo/omarchy/scripts/post-update.sh" "$lib/omarchy-caelestia-post-update"
install -m 755 "$editor" "$lib/omarchy-caelestia-bindings"
install -m 644 "$repo/omarchy/scripts/hypr-geometry.lua" "$lib/hypr-geometry.lua"
install -m 755 "$repo/omarchy/hooks/theme-set-caelestia.sh" "$lib/omarchy-theme-sync"
install -D -m 644 "$repo/omarchy/material/material-theme.py" "$lib/material/material-theme.py"
install -m 644 "$repo/omarchy/material/"{generator,score}.py "$lib/material/"
install -D -m 644 "$repo/omarchy/clipboard/manifest.json" "$lib/clipboard/manifest.json"
install -m 644 "$repo/omarchy/clipboard/ClipboardBridge.qml" "$lib/clipboard/ClipboardBridge.qml"
ln -s -- "${OMARCHY_PATH:-/usr/share/omarchy}/shell/plugins/clipboard" "$lib/clipboard/native"
touch "$release/.omarchy-caelestia-managed"
printf '%s\n' "$source_repo" >"$release/.omarchy-caelestia-source"
"$lib/omarchy-caelestia-post-update" --fingerprint >"$release/.omarchy-caelestia-packages"
"$lib/omarchy-caelestia-post-update" --verify-libraries "$release/lib/qt6/qml/Caelestia"

cp -p -- "$bindings" "$staging/expected-bindings"
python3 "$editor" install "$staging/expected-bindings"
luac -p "$staging/expected-bindings"

if [[ -x "$target" ]]; then
    if "$target" status; then
        was_running=1
    fi
    "$target" stop
    old_stopped=1
fi
if [[ -d "$prefix" ]]; then
    mv -- "$prefix" "$previous"
    old_moved=1
elif [[ ! -e "$state/disabled" ]]; then
    touch "$state/disabled"
    disabled_created=1
fi
mv -- "$release" "$prefix"
swapped=1
if [[ ! -L "$controller" ]]; then
    ln -s -- "$target" "$controller"
    linked=1
fi

if ! cmp -s -- "$bindings" "$staging/expected-bindings"; then
    backup=$(mktemp "$state/backups/bindings.lua.XXXXXXXX")
    cp -p -- "$bindings" "$backup"
    python3 "$editor" install "$bindings"
    bindings_changed=1
    hyprctl reload config-only | grep -Fxq ok
    errors=$(hyprctl configerrors)
    [[ -z "$errors" ]] || die "$errors"
fi

(( ! was_running )) || "$target" on
trap - EXIT
(( ! old_moved )) || rm -rf -- "$previous"
rm -rf -- "$staging"
printf 'Caelestia staged at %s\n' "$prefix"
bash "$prefix/lib/caelestia/omarchy-caelestia-post-update" --register ||
    printf '%s\n' 'Caelestia could not register its Omarchy post-update hook.' >&2
if ! bash "$repo/omarchy/clipboard.sh" install; then
    printf '%s\n' 'Caelestia clipboard extension unavailable; the native clipboard picker will be used.' >&2
fi
if (( ! was_running )); then
    printf '%s\n' 'Enable Caelestia with Super+Alt+F12 or omarchy-caelestia-toggle on.'
fi
