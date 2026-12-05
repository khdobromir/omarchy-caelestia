# Omarchy + Caelestia

Caelestia provides the bar, launcher, dashboard, side panels and desktop effects on Omarchy. Omarchy continues to run its session services, including the lockscreen, notifications, polkit, wallpaper, dock and power management. The integration targets Omarchy 4.6 with Lua-configured Hyprland 0.57 and Quickshell 0.3.2.

## Install

Install the native build dependencies before running the installer. Alongside Qt 6, PipeWire, libqalculate and lm_sensors, Caelestia uses the aubio SDK, the **libcava SDK** and the **M3Shapes** QML module. The installer checks capabilities and reports missing dependencies. It runs with user permissions. Caelestia renders the bundled Google Sans Flex font and benefits from Rubik and Material Symbols Rounded for the rest of the interface.

From the Hyprland session run:

```bash
./omarchy/install.sh
```

This stages a Release build in the local data directory, adds a backed-up block to `hypr/bindings.lua` and creates the controller symlink in `~/.local/bin`. A fresh install starts disabled. Pass `--skip-deps` when providing the dependencies in a custom build environment through CMake, pkg-config and the QML import path. If an installation from the previous installer is present, migrate its bindings and files before installing this version. The installer reports the conflicting path.

| Control | Action |
| --- | --- |
| Super+Space | Caelestia launcher when ready, Omarchy root menu otherwise |
| Super+Alt+F12 | Switch between Caelestia and the native Omarchy bar |
| Super+Alt+C | Omarchy capture menu |
| `omarchy-caelestia-toggle on` or `off` | Select a shell and save the choice for the next login |
| `omarchy-caelestia-toggle status` | Exit successfully when the managed Caelestia is ready in this session |

The supervisor waits for Omarchy IPC and the Caelestia bar before hiding the Omarchy bar. It restores the bar on exit and after a Caelestia crash if it was visible before activation. A subsequent controller invocation recovers the bar after an interrupted supervisor. The log lives at `${XDG_STATE_HOME:-~/.local/state}/omarchy-caelestia/caelestia.log`.

While Caelestia is active, a session-scoped Hyprland override uses the upstream window radius, border width and gaps, including the larger outer gap for a single window. Stopping Caelestia reloads Omarchy's own geometry settings.

## Themes, wallpaper and system functions

The integration watches Omarchy's active theme and background. It converts the Omarchy palette to Caelestia's color roles and tracks Omarchy's resolved background path for Caelestia. The desktop layer remains transparent so Omarchy can render both static and video backgrounds. Selecting a wallpaper in Caelestia invokes Omarchy's background switcher.

Volume and brightness retain the native Omarchy OSD and keys. Caelestia displays status icons from Quickshell's SystemTray model. The sidebar opens Omarchy's notification history, and the utilities toggle uses Omarchy's do-not-disturb state. The existing generic third-party widget menu can still open panels exposed by Omarchy.

Override a widget icon with a Material Symbols name in `~/.config/caelestia/omarchy-plugins.json`, for example `{"icons":{"example.widget":"extension"}}`.

Caelestia's upstream screen recorder and independent scheme/variant commands require the optional `caelestia` CLI. Omarchy's capture and theme menus are available without it.

## Update and uninstall

```bash
./omarchy/update.sh
./omarchy/uninstall.sh
```

Update stages the build before stopping a managed Caelestia instance. It preserves the selection and restores the previous build if an active update fails to start. Uninstall removes the managed Lua block and user-local installation while preserving user edits, Caelestia settings, logs and backups.

See [AUDIT.md](AUDIT.md), [PLAN.md](PLAN.md) and [BENCHMARKS.md](BENCHMARKS.md) for the local environment, test results and outstanding desktop acceptance.
