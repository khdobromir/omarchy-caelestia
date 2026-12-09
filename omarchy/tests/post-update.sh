#!/usr/bin/env bash
set -euo pipefail

repo="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
tmp=$(mktemp -d)
trap 'rm -rf -- "$tmp"' EXIT

export HOME="$tmp/home" XDG_RUNTIME_DIR="$tmp/run" XDG_DATA_HOME="$tmp/data" XDG_STATE_HOME="$tmp/state"
export HYPRLAND_INSTANCE_SIGNATURE=fixture WAYLAND_DISPLAY=wayland-fixture
export PATH="$tmp/bin:$PATH" CAELESTIA_UPDATE_TEST="$tmp"
prefix="$XDG_DATA_HOME/omarchy-caelestia"
state="$XDG_STATE_HOME/omarchy-caelestia"
worker="$prefix/lib/caelestia/omarchy-caelestia-post-update"
hook="$HOME/.config/omarchy/hooks/post-update.d/50-omarchy-caelestia"
source_repo="$tmp/source"
mkdir -p "$tmp/bin" "$state" "$prefix/lib/caelestia" "$prefix/lib/qt6/qml/Caelestia/lib" "$XDG_RUNTIME_DIR" "$source_repo"
touch "$prefix/.omarchy-caelestia-managed" "$tmp/events"
touch "$prefix/lib/qt6/qml/Caelestia/"{libcaelestia-coreplugin.so,lib/libcaelestia-core.so}
mkdir -p "$prefix/etc/xdg/quickshell/caelestia"
touch "$prefix/etc/xdg/quickshell/caelestia/shell.qml"
install -m 755 /usr/bin/true "$prefix/lib/caelestia/version"
install -m 755 "$repo/omarchy/scripts/post-update.sh" "$worker"
printf '%s\n' "$source_repo" >"$prefix/.omarchy-caelestia-source"
cat >"$tmp/bin/pacman" <<'STUB'
#!/usr/bin/env bash
[[ $1 != -Q ]] || cat "$CAELESTIA_UPDATE_TEST/packages"
STUB
cat >"$tmp/bin/ldd" <<'STUB'
#!/usr/bin/env bash
test ! -e "$CAELESTIA_UPDATE_TEST/missing-library"
STUB
cat >"$tmp/bin/hyprctl" <<'STUB'
#!/usr/bin/env bash
case "$*" in
    '-j version') printf '%s\n' '{"version":"0.57.2"}' ;;
    configerrors) [[ ! -e "$CAELESTIA_UPDATE_TEST/bad-config" ]] || printf '%s\n' 'invalid bindings' ;;
esac
STUB
cat >"$tmp/bin/quickshell" <<'STUB'
#!/usr/bin/env bash
case "$*" in
    --version) echo 'quickshell 0.3.2' ;;
    *'desktop ready') [[ ! -e "$CAELESTIA_UPDATE_TEST/not-ready" ]] && echo true ;;
esac
STUB
cat >"$tmp/bin/omarchy-shell" <<'STUB'
#!/usr/bin/env bash
test ! -e "$CAELESTIA_UPDATE_TEST/no-ipc" || exit 1
echo ok
STUB
cat >"$tmp/bin/omarchy" <<'STUB'
#!/usr/bin/env bash
exit 0
STUB
cat >"$tmp/bin/omarchy-update-lock" <<'STUB'
#!/usr/bin/env bash
[[ $1 == held && -n ${OMARCHY_UPDATE_LOCK_FD:-} ]]
STUB
cat >"$prefix/lib/caelestia/omarchy-caelestia-toggle" <<'STUB'
#!/usr/bin/env bash
case "$1" in
    status) [[ ! -e "$XDG_STATE_HOME/omarchy-caelestia/disabled" ]] ;;
    stop) echo stop >>"$CAELESTIA_UPDATE_TEST/events" ;;
esac
STUB
chmod +x "$tmp/bin/"* "$prefix/lib/caelestia/omarchy-caelestia-toggle"
cat >"$prefix/lib/caelestia/omarchy-caelestia-bindings" <<'STUB'
#!/usr/bin/env bash
case "$1" in
    check) test ! -e "$CAELESTIA_UPDATE_TEST/missing-bindings" ;;
    repair)
        echo repair >>"$CAELESTIA_UPDATE_TEST/events"
        rm "$CAELESTIA_UPDATE_TEST/missing-bindings"
        ;;
esac
STUB
chmod +x "$prefix/lib/caelestia/omarchy-caelestia-bindings"

mkdir "$source_repo/omarchy"
mkdir "$source_repo/omarchy/scripts"
touch "$source_repo/omarchy/scripts/build.py"
cp "$worker" "$source_repo/omarchy/post-update-fixture"
cat >"$source_repo/omarchy/update.sh" <<'STUB'
#!/usr/bin/env bash
set -euo pipefail
test "$*" = --skip-deps
[[ $CAELESTIA_INSTALL_REVISION =~ ^[0-9a-f]{40}$ ]]
test -d "$CAELESTIA_INSTALL_SOURCE/.git"
test ! -e "$(dirname "$0")/../dirty"
prefix="$XDG_DATA_HOME/omarchy-caelestia"
echo rebuild >>"$CAELESTIA_UPDATE_TEST/events"
test ! -e "$CAELESTIA_UPDATE_TEST/fail-build"
"$prefix/lib/caelestia/omarchy-caelestia-post-update" --fingerprint >"$prefix/.omarchy-caelestia-packages"
STUB
git -C "$source_repo" init -q
git -C "$source_repo" add omarchy
git -C "$source_repo" -c user.name=Fixture -c user.email=fixture@example.invalid commit -qm fixture
touch "$source_repo/dirty"

printf '%s\n' 'omarchy-dev 4.6' 'hyprland 0.57' 'quickshell 0.3' 'qt6-base 6.12' 'qt6-declarative 6.12' 'qt6-m3shapes 1.0' >"$tmp/packages"
"$worker" --fingerprint >"$prefix/.omarchy-caelestia-packages"
"$worker" --register
test "$(readlink "$hook")" = "$worker"

touch "$XDG_RUNTIME_DIR/omarchy-update.lock"
exec 5>"$XDG_RUNTIME_DIR/omarchy-update.lock"
flock -x 5
OMARCHY_UPDATE_LOCK_FD=5 bash "$hook"
for _ in {1..30}; do
    [[ -e "$state/post-update.lock" ]] && break
    sleep .05
done
test -e "$state/post-update.pending"
test ! -s "$tmp/events"
sed -i 's/qt6-declarative 6.12/qt6-declarative 6.13/' "$tmp/packages"
OMARCHY_UPDATE_LOCK_FD=5 bash "$hook"
flock -u 5
for _ in {1..80}; do
    [[ ! -e "$state/post-update.pending" ]] && break
    sleep .05
done
test "$(cat "$tmp/events")" = rebuild
sleep .15
test "$(cat "$tmp/events")" = rebuild

touch "$state/disabled" "$state/post-update.pending"
sed -i -e 's/omarchy-dev 4.6/omarchy-dev 4.7/' -e 's/hyprland 0.57/hyprland 0.58/' "$tmp/packages"
printf '%s\n' 'qt6-webengine 6.140' >>"$tmp/packages"
"$worker" --dry-run | grep 'Skip build' >/dev/null
"$worker" --resume
test "$(grep -c '^rebuild$' "$tmp/events")" = 1
touch "$state/post-update.pending"
sed -i 's/qt6-base 6.12/qt6-base 6.13/' "$tmp/packages"
"$worker" --resume
test -e "$state/disabled"
test "$(grep -c '^rebuild$' "$tmp/events")" = 2
touch "$state/post-update.pending"
"$worker" --resume
test "$(grep -c '^rebuild$' "$tmp/events")" = 2

touch "$tmp/missing-bindings" "$state/post-update.pending"
"$worker" --resume
test "$(grep -c '^rebuild$' "$tmp/events")" = 2
test "$(tail -n1 "$tmp/events")" = repair

touch "$tmp/fail-build" "$state/post-update.pending"
printf '%s\n' 'libqalculate 5.14' >>"$tmp/packages"
if "$worker" --resume; then
    echo "Expected the compatibility check to fail after the build refusal" >&2
    exit 1
fi
test "$(tail -n1 "$tmp/events")" = rebuild
test -e "$state/post-update.pending"
test -e "$state/disabled"
rm "$tmp/fail-build"
"$worker" --resume
test ! -e "$state/post-update.pending"

touch "$tmp/no-ipc" "$state/post-update.pending"
if "$worker" --resume; then
    echo "Accepted a session without Omarchy IPC" >&2
    exit 1
fi
test "$(tail -n1 "$tmp/events")" = rebuild
test "$(grep -c '^rebuild$' "$tmp/events")" = 4
rm "$tmp/no-ipc"

touch "$tmp/missing-library"
"$worker" --dry-run | grep 'fails library checks' >/dev/null
test "$(grep -c '^rebuild$' "$tmp/events")" = 4
rm "$tmp/missing-library"
"$worker" --check
test ! -e "$state/post-update.pending"
test "$(grep -c '^rebuild$' "$tmp/events")" = 4
test "$(grep -c '^stop$' "$tmp/events" || true)" = 0

"$worker" --unregister
test ! -L "$hook"
printf 'user hook\n' >"$hook"
"$worker" --register || true
"$worker" --unregister
test "$(cat "$hook")" = 'user hook'
echo 'Post-update locking, ABI checks, lightweight reconciliation, retry and hook ownership verified'
