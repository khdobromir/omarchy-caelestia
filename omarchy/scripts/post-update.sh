#!/usr/bin/env bash
set -euo pipefail

prefix="${XDG_DATA_HOME:-$HOME/.local/share}/omarchy-caelestia"
state="${XDG_STATE_HOME:-$HOME/.local/state}/omarchy-caelestia"
hook="$HOME/.config/omarchy/hooks/post-update.d/50-omarchy-caelestia"
worker="$prefix/lib/caelestia/omarchy-caelestia-post-update"
controller="$prefix/lib/caelestia/omarchy-caelestia-toggle"
shell="$prefix/etc/xdg/quickshell/caelestia/shell.qml"
bindings="${XDG_CONFIG_HOME:-$HOME/.config}/hypr/bindings.lua"
pending="$state/post-update.pending"
log="$state/post-update.log"

owned_hook() { [[ -L "$hook" && $(readlink -- "$hook") == "$worker" ]]; }

fingerprint() {
    pacman -Q | awk '$1 ~ /^(omarchy($|[-])|hyprland($|[-])|quickshell($|[-])|qt6-)/ {print}'
}

verify_libraries() {
    local directory=$1 library links
    [[ -d "$directory" ]] || return 1
    while IFS= read -r -d '' library; do
        links=$(ldd "$library") || return 1
        if [[ $links == *'not found'* ]]; then
            printf 'Unresolved libraries in %s\n%s\n' "$library" "$links" >&2
            return 1
        fi
    done < <(find "$directory" -type f -name '*.so' -print0)
}

available() {
    local command errors
    for command in hyprctl quickshell omarchy omarchy-shell omarchy-menu git cmake ninja python3 luac; do
        command -v "$command" >/dev/null || { printf 'Missing command: %s\n' "$command" >&2; return 1; }
    done
    pacman -T qt6-base qt6-wayland qt6-declarative qt6-m3shapes qt6-imageformats >/dev/null &&
        quickshell --version >/dev/null &&
        hyprctl -j version | jq -e 'type == "object" and length > 0' >/dev/null &&
        errors=$(hyprctl configerrors) && [[ -z $errors ]] &&
        [[ $(timeout 3s omarchy-shell shell ping 2>/dev/null) == ok ]]
}

session_environment() {
    [[ -n ${XDG_RUNTIME_DIR:-} ]] || return 1
    if [[ -z ${WAYLAND_DISPLAY:-} || -z ${HYPRLAND_INSTANCE_SIGNATURE:-} ]]; then
        local saved="$XDG_RUNTIME_DIR/omarchy-caelestia/session"
        [[ -r "$saved" ]] || return 1
        IFS=: read -r HYPRLAND_INSTANCE_SIGNATURE WAYLAND_DISPLAY <"$saved"
        [[ -n $HYPRLAND_INSTANCE_SIGNATURE && -S $WAYLAND_DISPLAY ]] || return 1
        export HYPRLAND_INSTANCE_SIGNATURE WAYLAND_DISPLAY
    fi
}

fallback() {
    printf 'Caelestia compatibility check failed. Restoring the native Omarchy profile.\n' >&2
    "$controller" stop 7>&- 8<&- || printf 'Caelestia profile cleanup needs another attempt.\n' >&2
    return 1
}

reconcile() {
    local wait_seconds=$1 native_lock packages source revision scratch ready
    [[ -f "$pending" && -f "$prefix/.omarchy-caelestia-managed" ]] || return 0
    exec 7>"$state/post-update.lock"
    flock -n 7 || return 1
    session_environment || { printf 'Deferred Caelestia check until a Hyprland session is available.\n'; return 1; }

    native_lock="$XDG_RUNTIME_DIR/omarchy-update.lock"
    if [[ -L "$native_lock" ]]; then
        printf 'Unexpected Omarchy update lock: %s\n' "$native_lock" >&2
        return 1
    fi
    if [[ -f "$native_lock" ]]; then
        exec 8<"$native_lock"
        # AUR updates and the reboot prompt both run after the post-update hook.
        flock -s -w "$wait_seconds" 8 || return 1
    fi

    [[ -f "$prefix/.omarchy-caelestia-managed" ]] || return 0
    if ! available || ! packages=$(fingerprint); then
        fallback
        return 1
    fi
    ready=true
    if "$controller" status; then
        ready=$(timeout 3s quickshell ipc -p "$shell" call desktop ready 2>/dev/null) || ready=false
    fi
    if [[ -n "$packages" && -r "$prefix/.omarchy-caelestia-packages" &&
        $packages == "$(<"$prefix/.omarchy-caelestia-packages")" && $ready == true ]] &&
        "$prefix/lib/caelestia/omarchy-caelestia-bindings" check "$bindings" &&
        verify_libraries "$prefix/lib/qt6/qml/Caelestia"; then
        rm -f -- "$pending"
        printf 'Caelestia remains compatible after the Omarchy update.\n'
        return 0
    fi

    source=$(cat "$prefix/.omarchy-caelestia-source") || { fallback; return 1; }
    revision=$(git -C "$source" rev-parse --verify HEAD) || { fallback; return 1; }
    scratch=$(mktemp -d "$state/.post-update.XXXXXXXX")
    cleanup_directory=$scratch
    trap 'rm -rf -- "$cleanup_directory"' EXIT
    if GIT_NO_LAZY_FETCH=1 git -C "$source" archive "$revision" | tar -xf - -C "$scratch" &&
        CAELESTIA_INSTALL_SOURCE="$source" CAELESTIA_INSTALL_REVISION="$revision" \
            bash "$scratch/omarchy/update.sh" --skip-deps 7>&- 8<&-; then
        rm -f -- "$pending"
        printf 'Caelestia rebuilt from local revision %s.\n' "$revision"
    else
        fallback
    fi
}

case "${1:-}" in
    --fingerprint) fingerprint ;;
    --verify-libraries) verify_libraries "$2" ;;
    --register)
        if ! owned_hook; then
            if [[ -e "$hook" || -L "$hook" ]]; then
                printf 'Post-update hook already exists: %s\n' "$hook" >&2
                exit 1
            fi
            mkdir -p -- "$(dirname "$hook")"
            ln -s -- "$worker" "$hook"
        fi
        ;;
    --unregister)
        if owned_hook; then rm -f -- "$hook"; fi
        ;;
    --resume) reconcile 0 ;;
    --reconcile) reconcile 1800 ;;
    "")
        [[ -f "$prefix/.omarchy-caelestia-managed" ]] || exit 0
        mkdir -p -- "$state"
        touch -- "$pending"
        if ! omarchy-update-lock held >/dev/null 2>&1; then
            printf 'Deferring Caelestia compatibility check until the next profile start.\n' >>"$log"
            exit 0
        fi
        # Close inherited FDs so this detached worker cannot hold Omarchy's update lock.
        python3 - "$worker" "$log" <<'PYTHON'
import os
import subprocess
import sys

worker, log = sys.argv[1:]
environment = os.environ.copy()
environment.pop("OMARCHY_UPDATE_LOCK_FD", None)
with open(log, "ab") as output:
    subprocess.Popen(["bash", worker, "--reconcile"], stdin=subprocess.DEVNULL,
                     stdout=output, stderr=output, close_fds=True, start_new_session=True,
                     env=environment)
PYTHON
        ;;
    *) exit 2 ;;
esac
