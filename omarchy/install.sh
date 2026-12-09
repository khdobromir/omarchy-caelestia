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
fi
[[ ! -L "$previous" ]] || die "Unexpected previous installation symlink: $previous"
if [[ -e "$previous" ]]; then
    [[ ! -e "$prefix" && -f "$previous/.omarchy-caelestia-managed" ]] ||
        die "An interrupted update left $previous. See the recovery instructions in README.md."
    mv -T -- "$previous" "$prefix"
    printf 'Recovered the previous installation at %s\n' "$prefix"
fi
if (( update )) && [[ ! -d "$prefix" ]]; then die "Caelestia is not installed."; fi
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
build_pid=
rollback() {
    local rc=$?
    if (( rc != 0 )); then
        printf '%s\n' "Installation failed. Restoring the previous installation." >&2
        if (( swapped )) && [[ ! -d "$release" ]]; then
            if ! "$target" stop; then
                printf 'New installation retained at %s for recovery.\n' "$prefix" >&2
                rm -rf -- "$staging"
                return
            fi
            rm -rf -- "$prefix"
        fi
        if (( old_moved )) && [[ -d "$previous" ]] && ! mv -T -- "$previous" "$prefix"; then
            printf 'Previous installation remains at %s.\n' "$previous" >&2
        fi
        if (( linked )) && [[ -L "$controller" && $(readlink -- "$controller") == "$target" ]]; then
            rm -f -- "$controller"
        fi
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
interrupt() {
    trap '' HUP INT TERM
    if [[ -n "$build_pid" ]]; then
        kill -TERM "$build_pid" 2>/dev/null || true
        wait "$build_pid" || true
    fi
    exit "$1"
}
trap rollback EXIT
trap 'interrupt 129' HUP
trap 'interrupt 130' INT
trap 'interrupt 143' TERM

source_repo="${CAELESTIA_INSTALL_SOURCE:-$repo}"
revision="${CAELESTIA_INSTALL_REVISION:-$(git -C "$repo" rev-parse --verify HEAD)}"
release="$staging/release"
post_update="$repo/omarchy/scripts/post-update.sh"
build_before=$(bash "$post_update" --fingerprint | bash "$post_update" --build-inputs)
[[ -n "$build_before" ]] || die "Cannot identify the native build dependencies."
python3 -u "$repo/omarchy/scripts/build.py" "$repo" "$release" "$revision" 9>&- &
build_pid=$!
build_status=0
wait "$build_pid" || build_status=$?
build_pid=
(( build_status == 0 )) || exit "$build_status"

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
[[ $build_before == "$("$lib/omarchy-caelestia-post-update" --build-inputs <"$release/.omarchy-caelestia-packages")" ]] ||
    die "Native dependencies changed during staging. Retry after the system update."
"$lib/omarchy-caelestia-post-update" --verify-libraries "$release/lib/qt6/qml/Caelestia"

cp -p -- "$bindings" "$staging/expected-bindings"
python3 "$editor" install "$staging/expected-bindings"
luac -p "$staging/expected-bindings"

if [[ -x "$target" ]]; then
    if "$target" status; then
        was_running=1
    fi
    old_stopped=1
    "$target" stop
fi
if [[ -d "$prefix" ]]; then
    old_moved=1
    mv -T -- "$prefix" "$previous"
elif [[ ! -e "$state/disabled" ]]; then
    disabled_created=1
    touch "$state/disabled"
fi
swapped=1
mv -T -- "$release" "$prefix"
if [[ ! -L "$controller" ]]; then
    linked=1
    ln -s -- "$target" "$controller"
fi

if ! cmp -s -- "$bindings" "$staging/expected-bindings"; then
    backup=$(mktemp "$state/backups/bindings.lua.XXXXXXXX")
    cp -p -- "$bindings" "$backup"
    bindings_changed=1
    python3 "$editor" install "$bindings"
    [[ $(hyprctl reload config-only) == ok ]]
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
