#!/usr/bin/env bash
set -euo pipefail

prefix="${XDG_DATA_HOME:-$HOME/.local/share}/omarchy-caelestia"
state="${XDG_STATE_HOME:-$HOME/.local/state}/omarchy-caelestia"
hook="$HOME/.config/omarchy/hooks/post-update.d/50-omarchy-caelestia"
worker="$prefix/lib/caelestia/omarchy-caelestia-post-update"
controller="$prefix/lib/caelestia/omarchy-caelestia-toggle"
editor="$prefix/lib/caelestia/omarchy-caelestia-bindings"
shell="$prefix/etc/xdg/quickshell/caelestia/shell.qml"
bindings="${XDG_CONFIG_HOME:-$HOME/.config}/hypr/bindings.lua"
pending="$state/post-update.pending"
log="$state/post-update.log"
stamp="$prefix/.omarchy-caelestia-packages"

owned_hook() { [[ -L "$hook" && $(readlink -- "$hook") == "$worker" ]]; }

fingerprint() {
    pacman -Q | awk '$1 ~ /^(omarchy($|-)|hyprland($|-)|quickshell($|-)|qt6-|glibc$|libgcc$|gcc-libs$|libstdc\+\+$|libqalculate$|libpipewire$|aubio$|libcava$|cava$|lm_sensors$)/'
}

build_inputs() {
    awk '$1 ~ /^(qt6-(base|declarative|shadertools)(-git)?|libqalculate|libpipewire|aubio|libcava|cava|lm_sensors)$/'
}

verify_libraries() (
    local directory=$1 library links
    [[ -f "$directory/libcaelestia-coreplugin.so" && -f "$directory/lib/libcaelestia-core.so" ]] || return 1
    shopt -s globstar nullglob
    for library in "$directory"/**/*.so; do
        links=$(ldd -r "$library" 2>&1) || { printf '%s: %s\n' "$library" "$links" >&2; return 1; }
        if [[ $links == *'not found'* || $links == *'undefined symbol'* ]]; then
            printf 'Unresolved libraries in %s\n%s\n' "$library" "$links" >&2
            return 1
        fi
    done
)

available() {
    local command errors
    for command in hyprctl quickshell omarchy omarchy-shell omarchy-menu jq; do
        command -v "$command" >/dev/null || { printf 'Missing command: %s\n' "$command" >&2; return 1; }
    done
    pacman -T qt6-base qt6-wayland qt6-declarative qt6-m3shapes qt6-imageformats &&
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

message() { printf '[%(%F %T %z)T] %s\n' -1 "$*"; }

plan() {
    packages=$(fingerprint) && [[ -n "$packages" ]] || return 1
    installed=
    if [[ -r "$stamp" ]]; then installed=$(<"$stamp"); fi
    rebuild=
    if [[ $(build_inputs <<<"$packages") != "$(build_inputs <<<"$installed")" ]]; then
        rebuild="Native build dependencies changed"
    elif [[ ! -x "$prefix/lib/caelestia/version" || ! -f "$shell" ]] ||
        ! verify_libraries "$prefix/lib/qt6/qml/Caelestia"; then
        rebuild="Installed Caelestia build is incomplete or fails library checks"
    fi
    if [[ -n "$rebuild" ]]; then message "Build: $rebuild"; else message "Skip build: native inputs and libraries verified"; fi
    if [[ $packages != "$installed" ]]; then
        message "Package changes:"
        diff -U0 --label installed --label current <(printf '%s\n' "$installed") <(printf '%s\n' "$packages") ||
            [[ $? == 1 ]] || return 1
    fi
}

finish() {
    local rc=$?
    if [[ -n ${scratch:-} ]]; then rm -rf -- "$scratch"; fi
    message "Finished in ${SECONDS}s (status $rc)"
    if (( rc == 75 )) && command -v notify-send >/dev/null; then
        timeout 3s notify-send "Caelestia update deferred" "CPU temperature check deferred the build. See $log." || true
    fi
}

interrupt() {
    trap '' HUP INT TERM
    if [[ -n ${child:-} ]]; then
        kill -TERM "$child" 2>/dev/null || true
        wait "$child" || true
    fi
    exit "$1"
}

reconcile() {
    local wait_seconds=$1 reason=$2 native_lock packages installed rebuild source revision rc snapshot old_umask
    [[ -f "$prefix/.omarchy-caelestia-managed" ]] || return 0
    mkdir -p -- "$state"
    exec 7>>"$state/post-update.lock"
    flock -n 7 || { printf 'A Caelestia check is already running.\n' >&2; return 1; }
    if [[ $reason == manual ]]; then touch -- "$pending"; fi
    [[ -f "$pending" ]] || return 0
    if [[ -f "$log" ]] && (( $(stat -c %s -- "$log") >= 1048576 )); then
        mv -fT -- "$log" "$log.1"
    fi
    exec >>"$log" 2>&1
    SECONDS=0
    trap finish EXIT
    trap 'interrupt 129' HUP
    trap 'interrupt 130' INT
    trap 'interrupt 143' TERM
    message "Started ($reason)"
    session_environment || { message "Deferred: no Hyprland session"; return 1; }

    native_lock="$XDG_RUNTIME_DIR/omarchy-update.lock"
    if [[ -L "$native_lock" || ( -e "$native_lock" && ! -f "$native_lock" ) ]]; then
        message "Unexpected Omarchy update lock: $native_lock"
        return 1
    fi
    # Open the same inode as Omarchy even when this is the first run since login.
    # AUR updates and the reboot prompt both run after the post-update hook.
    old_umask=$(umask)
    umask 077
    exec 8>>"$native_lock"
    umask "$old_umask"
    flock -s -w "$wait_seconds" 8 &
    child=$!
    rc=0
    wait "$child" || rc=$?
    child=
    (( rc == 0 )) || { message "Deferred: Omarchy still holds the update lock"; return 1; }
    if [[ -e /var/lib/pacman/db.lck ]]; then
        message "Deferred: pacman database is locked"
        return 1
    fi

    exec 9>>"$state/operation.lock"
    flock -w 25 9 || { message "Deferred: another profile operation is running"; return 1; }
    [[ -f "$prefix/.omarchy-caelestia-managed" ]] || return 0
    available || { message "Deferred: session or runtime dependencies are unavailable"; return 1; }
    plan || return 1
    if [[ -z "$rebuild" ]]; then
        if CAELESTIA_OPERATION_LOCKED=1 "$controller" status &&
            [[ $(timeout 3s quickshell ipc -p "$shell" call desktop ready 2>/dev/null) != true ]]; then
            message "Deferred: active Caelestia instance did not report readiness"
            return 1
        fi
        if ! "$editor" check "$bindings"; then
            "$editor" repair "$bindings" "$state/backups" || return 1
            message "Repaired managed Hyprland bindings"
        fi
        if [[ $packages != "$installed" ]]; then
            snapshot=$(mktemp "$prefix/.packages.XXXXXXXX")
            if ! { printf '%s\n' "$packages" >"$snapshot" && mv -fT -- "$snapshot" "$stamp"; }; then
                rm -f -- "$snapshot"
                return 1
            fi
        fi
        rm -f -- "$pending"
        return 0
    fi
    # The installer takes this lock itself across staging and activation.
    exec 9>&-

    source=$(cat "$prefix/.omarchy-caelestia-source") || return 1
    revision=$(git -C "$source" rev-parse --verify HEAD) || return 1
    scratch=$(mktemp -d "$state/.post-update.XXXXXXXX")
    GIT_NO_LAZY_FETCH=1 git -C "$source" archive "$revision" | tar -xf - -C "$scratch" || return 1
    if [[ ! -f "$scratch/omarchy/scripts/build.py" ]]; then
        message "Deferred: local revision $revision predates the guarded installer"
        return 1
    fi
    message "Staging local revision $revision"
    CAELESTIA_INSTALL_SOURCE="$source" CAELESTIA_INSTALL_REVISION="$revision" \
        bash "$scratch/omarchy/update.sh" --skip-deps 7>&- 8<&- &
    child=$!
    rc=0
    wait "$child" || rc=$?
    child=
    (( rc == 0 )) || return "$rc"
    rm -f -- "$pending"
}

case "${1:-}" in
    --fingerprint) fingerprint ;;
    --build-inputs) build_inputs ;;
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
    --dry-run)
        [[ -f "$prefix/.omarchy-caelestia-managed" ]] || exit 1
        plan
        if ! "$editor" check "$bindings"; then message "Verify and repair managed Hyprland bindings"; fi
        ;;
    --check)
        printf 'Caelestia check log: %s\n' "$log"
        reconcile 0 manual
        ;;
    --resume) reconcile 0 session ;;
    --reconcile) reconcile 1800 omarchy-hook ;;
    "")
        [[ -f "$prefix/.omarchy-caelestia-managed" ]] || exit 0
        mkdir -p -- "$state"
        touch -- "$pending"
        if ! omarchy-update-lock held >/dev/null 2>&1; then
            printf 'Deferring Caelestia compatibility check until the next profile start.\n'
            exit 0
        fi
        # The detached worker must not inherit Omarchy's exclusive lock.
        python3 - "$worker" <<'PYTHON'
import os
import subprocess
import sys

environment = os.environ.copy()
environment.pop("OMARCHY_UPDATE_LOCK_FD", None)
subprocess.Popen(["bash", sys.argv[1], "--reconcile"], stdin=subprocess.DEVNULL,
                 stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, close_fds=True,
                 start_new_session=True, env=environment)
PYTHON
        ;;
    *) exit 2 ;;
esac
