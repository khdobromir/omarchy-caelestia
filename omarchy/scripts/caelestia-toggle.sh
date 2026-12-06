#!/usr/bin/env bash
set -euo pipefail

prefix="${XDG_DATA_HOME:-$HOME/.local/share}/omarchy-caelestia"
state_home="${XDG_STATE_HOME:-$HOME/.local/state}"
state="$state_home/omarchy-caelestia"
shell="$prefix/etc/xdg/quickshell/caelestia/shell.qml"
self="$prefix/lib/caelestia/omarchy-caelestia-toggle"
geometry_profile="$prefix/lib/caelestia/hypr-geometry.lua"
geometry="$state_home/omarchy/toggles/hypr/zz-omarchy-caelestia-geometry.lua"
disabled="$state/disabled"
bar_flag="$HOME/.local/state/omarchy/toggles/bar-off"
bar_restore="$state/restore-omarchy-bar"

die() { printf '%s\n' "$*" >&2; exit 1; }

require_session() {
    [[ -n ${XDG_RUNTIME_DIR:-} && -n ${WAYLAND_DISPLAY:-} && -n ${HYPRLAND_INSTANCE_SIGNATURE:-} ]] ||
        die "Run this command inside the Hyprland session."
    display="$WAYLAND_DISPLAY"
    [[ $display == /* ]] || display="$XDG_RUNTIME_DIR/$display"
    [[ -S "$display" ]] || die "Wayland display is unavailable: $display"
    runtime="$XDG_RUNTIME_DIR/omarchy-caelestia"
    session="$HYPRLAND_INSTANCE_SIGNATURE:$display"
    mkdir -p -- "$runtime" "$state"
}

owned_session() {
    [[ -f "$runtime/session" && $(<"$runtime/session") == "$session" ]]
}

restore_bar() {
    [[ -f "$bar_restore" ]] || return 0
    omarchy toggle bar off && [[ ! -e "$bar_flag" ]] && rm -f -- "$bar_restore"
}

managed_plugins=(omarchy.notifications omarchy.dock)

disable_plugins() {
    local plugins plugin enabled
    plugins=$(omarchy plugin list --json) || return 1
    for plugin in "${managed_plugins[@]}"; do
        enabled=$(jq -er --arg id "$plugin" '.[] | select(.id == $id) | .enabled | booleans | tostring' <<<"$plugins") || return 1
        if [[ $enabled == true ]]; then
            touch "$state/restore-$plugin" && omarchy plugin disable "$plugin" || return 1
        fi
    done
}

notification_bus() {
    busctl --user --timeout=1s call org.freedesktop.DBus /org/freedesktop/DBus org.freedesktop.DBus "$1" s org.freedesktop.Notifications
}

wait_for_release() {
    local deadline=$((SECONDS + $1))
    until [[ $(notification_bus NameHasOwner) == "b false" ]]; do
        (( SECONDS < deadline )) || return 1
        sleep .15
    done
}

release_notifications() {
    wait_for_release 1 && return
    local owner lock_status=0
    owner=$(notification_bus GetConnectionUnixProcessID) || return 1
    quickshell list -p "${OMARCHY_PATH:?}/shell" --json |
        jq -e --arg owner "$owner" 'length == 1 and ("u " + (.[0].pid|tostring)) == $owner' >/dev/null ||
        die "Another notification daemon owns org.freedesktop.Notifications."
    omarchy-hyprland-session-locked || lock_status=$?
    if [[ $lock_status != 1 ]] || ! omarchy-shell lock status |
        jq -e '(.locked == false and .requested == false and .pending == false and .sessionLocked == false and .secure == false)' >/dev/null; then
        die "Cannot restart Omarchy without a confirmed unlocked session."
    fi

    # Quickshell retains the bus name for its process lifetime. Omarchy's
    # restart waits for a new notification owner, so let Caelestia claim it.
    omarchy restart shell 8>&- &
    restart_pid=$!
    wait_for_release 35 || die "Omarchy did not release org.freedesktop.Notifications."
}

reload_geometry() {
    local errors
    hyprctl reload config-only | grep -Fxq ok || return 1
    errors=$(hyprctl configerrors) || return 1
    [[ -z "$errors" ]] || { printf '%s\n' "$errors" >&2; return 1; }
}

apply_geometry() {
    local staged
    mkdir -p -- "${geometry%/*}" || return 1
    staged=$(mktemp "${geometry%/*}/.caelestia-geometry.XXXXXXXX") || return 1
    if ! { cp -- "$geometry_profile" "$staged" && ln -T -- "$staged" "$geometry"; }; then
        rm -f -- "$staged"
        return 1
    fi
    rm -- "$staged"
    reload_geometry
}

restore_geometry() {
    [[ -e "$geometry" || -L "$geometry" ]] || return 0
    if [[ -L "$geometry" ]] || ! cmp -s -- "$geometry_profile" "$geometry"; then
        printf 'Hyprland geometry file differs from the managed profile: %s\n' "$geometry" >&2
        return 1
    fi
    # Keep the inactive drop-in until the native configuration is loaded.
    rm -f -- "$runtime/ready" "$runtime/session" && reload_geometry && rm -- "$geometry"
}

restore_desktop() {
    local result=0 plugin
    for plugin in "${managed_plugins[@]}"; do
        [[ -f "$state/restore-$plugin" ]] || continue
        omarchy plugin enable "$plugin" && rm -- "$state/restore-$plugin" || result=1
    done
    restore_geometry || result=$?
    restore_bar || result=$?
    return "$result"
}

cleanup_supervisor() {
    rm -f -- "$runtime/ready"
    if [[ -n ${child:-} ]]; then
        kill -TERM "$child" 2>/dev/null || true
        wait "$child" || true
    fi
    if [[ -n ${restart_pid:-} ]]; then
        wait "$restart_pid" || true
    fi
    rm -f -- "$runtime/session" "$runtime/pid"
    restore_desktop
}

supervise() {
    unset CAELESTIA_OPERATION_LOCKED
    exec 8>"$runtime/supervisor.lock"
    flock -n 8 || exit 1
    rm -f -- "$runtime/ready"
    printf '%s\n' "$session" > "$runtime/session"
    touch "$runtime/attempted"
    trap cleanup_supervisor EXIT
    trap 'exit 1' HUP INT TERM
    restore_bar
    [[ -f "$shell" ]] || die "Caelestia is not installed."
    local deadline=$((SECONDS + 15)) ready
    until timeout 1s omarchy-shell shell ping 2>/dev/null | grep -Fxq ok; do
        (( SECONDS < deadline )) || die "Omarchy shell IPC is unavailable."
        sleep .25
    done
    disable_plugins || die "Failed to suspend the Omarchy plugins."
    release_notifications
    local library="$prefix/lib/caelestia" imports="$prefix/lib/qt6/qml"
    mkdir -p -- "$state/wallpaper" "$state_home/caelestia"
    # The AUR M3Shapes plugin's RUNPATH misses the library beside it.
    env CAELESTIA_OMARCHY=1 CAELESTIA_LIB_DIR="$library" QS_DISABLE_CRASH_HANDLER=1 \
        QML_IMPORT_PATH="$imports${QML_IMPORT_PATH:+:$QML_IMPORT_PATH}" \
        LD_LIBRARY_PATH="${LD_LIBRARY_PATH:+$LD_LIBRARY_PATH:}/usr/lib/qt6/qml/M3Shapes" \
        quickshell -n -p "$shell" 8>&- &
    child=$!
    printf '%s\n' "$child" > "$runtime/pid"
    deadline=$((SECONDS + 15))
    while kill -0 "$child" 2>/dev/null && (( SECONDS < deadline )); do
        ready=$(timeout 1s quickshell ipc --pid "$child" call desktop ready 2>/dev/null) || ready=
        if [[ "$ready" == true && $(notification_bus GetConnectionUnixProcessID 2>/dev/null) == "u $child" ]] && kill -0 "$child" 2>/dev/null; then
            if [[ -n ${restart_pid:-} ]]; then
                wait "$restart_pid" || die "Omarchy shell failed to restart."
                unset restart_pid
                [[ $(notification_bus GetConnectionUnixProcessID) == "u $child" ]] || break
            fi
            if ! apply_geometry; then
                printf '%s\n' 'Failed to apply the Caelestia Hyprland geometry.' >&2
                break
            fi
            if [[ ! -f "$bar_flag" ]]; then
                touch "$bar_restore"
                if ! omarchy toggle bar on || [[ ! -f "$bar_flag" ]]; then
                    break
                fi
            fi
            touch "$runtime/ready"
            wait "$child"
            return
        fi
        sleep .15
    done
    die "Caelestia did not expose a ready desktop with ownership of org.freedesktop.Notifications."
}

runtime_busy() {
    ! flock -n "$runtime/supervisor.lock" true
}

instances() {
    quickshell list --all --json | jq -c --arg shell "$shell" '[.[] | select(.config_path == $shell) | .pid]'
}

start() {
    if runtime_busy; then
        owned_session && [[ -f "$runtime/ready" ]] ||
            die "Another session owns Caelestia, or its supervisor is recovering."
        return 0
    fi
    restore_desktop
    local running
    running=$(instances)
    [[ $running == "[]" ]] || die "Stop the unmanaged Caelestia instance before starting the supervisor."
    rm -f -- "$runtime/ready" "$runtime/attempted"
    setsid -f "$self" supervise 9>&- >"$state/caelestia.log" 2>&1 </dev/null
    local deadline=$((SECONDS + 150))
    while (( SECONDS < deadline )); do
        if [[ -f "$runtime/ready" ]] && owned_session && runtime_busy; then
            return 0
        fi
        sleep .15
        if [[ -f "$runtime/attempted" ]] && ! runtime_busy; then
            tail -n 1 "$state/caelestia.log" >&2
            die "Caelestia failed to start. See $state/caelestia.log"
        fi
    done
    die "Caelestia startup timed out. See $state/caelestia.log"
}

stop() {
    local running
    if runtime_busy; then
        owned_session || die "Caelestia belongs to another Hyprland session."
        local pid
        if [[ -f "$runtime/pid" ]]; then
            pid=$(<"$runtime/pid")
            running=$(instances)
            if jq -e --arg pid "$pid" 'map(tostring) | index($pid) != null' <<<"$running" >/dev/null; then
                timeout 8s quickshell kill --pid "$pid" || true
            fi
        fi
        flock -w 17 "$runtime/supervisor.lock" true ||
            die "Caelestia supervisor has not completed cleanup."
    fi
    restore_desktop
    running=$(instances)
    [[ $running == "[]" ]] || die "An unmanaged Caelestia is still running."
}

case "${1:-toggle}" in
    launcher)
        if [[ -n ${XDG_RUNTIME_DIR:-} && -n ${WAYLAND_DISPLAY:-} &&
              -f "$XDG_RUNTIME_DIR/omarchy-caelestia/ready" ]] &&
            timeout 2s quickshell ipc -p "$shell" call drawers toggle launcher >/dev/null 2>&1; then
            exit 0
        fi
        exec omarchy-menu toggle root
        ;;
    supervise)
        require_session
        supervise
        exit
        ;;
    on|off|start|stop|status|toggle)
        require_session
        if [[ ${CAELESTIA_OPERATION_LOCKED:-} != 1 && -f "$state/post-update.pending" &&
            -x "$prefix/lib/caelestia/omarchy-caelestia-post-update" ]]; then
            resume=0
            case "${1:-toggle}" in
                start) [[ ! -f "$disabled" ]] || exit 0 ;;
                on) resume=1 ;;
                toggle) runtime_busy || resume=1 ;;
            esac
            if (( resume )) || [[ ${1:-toggle} == start ]]; then
                "$prefix/lib/caelestia/omarchy-caelestia-post-update" --resume >>"$state/post-update.log" 2>&1 ||
                    die "Caelestia compatibility check is pending. See $state/post-update.log"
            fi
        fi
        exec 9>"$state/operation.lock"
        [[ ${CAELESTIA_OPERATION_LOCKED:-} == 1 ]] || flock -w 25 9
        ;;
    *)
        die "Usage: omarchy-caelestia-toggle [on|off|start|stop|status|toggle|launcher]"
        ;;
esac

case "${1:-toggle}" in
    start) [[ -f "$disabled" ]] || start ;;
    on) start; rm -f -- "$disabled" ;;
    off) stop; touch "$disabled" ;;
    stop) stop ;;
    status) owned_session && [[ -f "$runtime/ready" ]] && runtime_busy ;;
    toggle)
        if runtime_busy; then
            stop
            touch "$disabled"
        else
            start
            rm -f -- "$disabled"
        fi
        ;;
esac
