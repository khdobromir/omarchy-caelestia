#!/usr/bin/env bash
set -euo pipefail

missing=()
for command in cmake ninja c++ pkg-config quickshell hyprctl omarchy omarchy-shell python3 jq busctl flock setsid luac; do
    command -v "$command" >/dev/null || missing+=("$command")
done
if command -v pkg-config >/dev/null; then
    for module in aubio libqalculate libpipewire-0.3; do
        pkg-config --exists "$module" || missing+=("$module (pkg-config)")
    done
    pkg-config --exists libcava || pkg-config --exists cava || missing+=("libcava (SDK)")
fi
if command -v pacman >/dev/null; then
    for package in qt6-shadertools qt6-m3shapes qt6-imageformats lm_sensors; do
        pacman -T "$package" >/dev/null || missing+=("$package")
    done
fi
if (( ${#missing[@]} )); then
    printf 'Missing dependency: %s\n' "${missing[@]}" >&2
    exit 1
fi
