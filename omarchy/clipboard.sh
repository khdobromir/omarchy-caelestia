#!/usr/bin/env bash
set -euo pipefail

id=caelestia.clipboard
target="${XDG_DATA_HOME:-$HOME/.local/share}/omarchy-caelestia/lib/caelestia/clipboard"
link="$HOME/.config/omarchy/plugins/$id"

managed() { [[ -L "$link" && $(readlink -- "$link") == "$target" ]]; }

case ${1:-} in
    install)
        if managed; then
            omarchy-shell -q shell rescanPlugins
            exit 0
        fi
        [[ ! -e "$link" && ! -L "$link" && -r "$target/native/Clipboard.qml" ]] || exit 1
        # A disabled or previously cloned native plugin reflects the user's selection.
        omarchy plugin list --json | jq -e 'any(.[]; .id == "omarchy.clipboard" and .enabled)' >/dev/null || exit 1
        mkdir -p -- "${link%/*}"
        ln -sT -- "$target" "$link"
        if omarchy-shell shell rescanPlugins >/dev/null; then
            for attempt in {1..30}; do
                if omarchy plugin list --json | jq -e --arg id "$id" 'any(.[]; .id == $id)' >/dev/null; then
                    if omarchy plugin enable "$id" >/dev/null; then exit 0; fi
                    # Preserve the registered implementation if Omarchy cannot restore its source.
                    omarchy plugin disable "$id" >/dev/null || exit 1
                    break
                fi
                sleep .1
            done
        fi
        rm -- "$link"
        omarchy-shell -q shell rescanPlugins
        exit 1
        ;;
    uninstall)
        managed || exit 0
        omarchy plugin disable "$id" >/dev/null
        rm -- "$link"
        omarchy-shell -q shell rescanPlugins
        ;;
    *) printf 'Usage: %s install|uninstall\n' "$0" >&2; exit 2 ;;
esac
