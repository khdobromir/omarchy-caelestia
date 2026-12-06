# Omarchy + Caelestia

Caelestia provides the bar, launcher, dashboard, side panels, notifications and volume/brightness indicators on Omarchy. Omarchy continues to run its session services, including the lockscreen, polkit, wallpaper and power management. The integration targets Omarchy 4.6 with Lua-configured Hyprland 0.57 and Quickshell 0.3.2.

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
| Super+Shift+Alt+comma | Open or close Caelestia notification history |
| Super+Shift+comma | Clear Caelestia notification history |
| Super+Ctrl+Alt+comma | Toggle Caelestia Do Not Disturb |
| Super+Ctrl+V | Search clipboard history |
| Print or Super+Ctrl+Alt+C | Select an area or window in Caelestia, then edit, copy or save in Omasnap |
| Super+Alt+C | Omarchy capture menu |
| `omarchy-caelestia-toggle on` or `off` | Select a shell and save the choice for the next login |
| `omarchy-caelestia-toggle status` | Exit successfully when the managed Caelestia is ready in this session |

Before starting Caelestia the supervisor records and disables the enabled `omarchy.notifications` and `omarchy.dock` plugins. This removes the Omarchy dock's bottom-edge hover area and preserves dock visibility and pinned apps. The supervisor waits for the notification bus name to become free, then checks that the new Caelestia process owns it and that its bar is ready. If Quickshell keeps the name after the plugin unloads, the supervisor verifies the owner PID and lock state before invoking Omarchy’s native shell restart. The restart briefly refreshes the wallpaper, bar and shell services. A locked or indeterminate session, or another daemon owning the name, aborts the handoff. Failed startup, shutdown and shell crashes restore the previous plugin and bar state. A subsequent controller invocation retries interrupted cleanup. The log lives at `${XDG_STATE_HOME:-~/.local/state}/omarchy-caelestia/caelestia.log`.

While Caelestia is active, a session-scoped Hyprland override uses the upstream window radius, border width and gaps, including the larger outer gap for a single window. Stopping Caelestia reloads Omarchy's own geometry settings.

## Themes, wallpaper and system functions

The integration watches Omarchy's active theme and background. It converts the Omarchy palette to Caelestia's color roles and tracks Omarchy's resolved background path for Caelestia. The desktop layer remains transparent so Omarchy can render both static and video backgrounds. Selecting a wallpaper in Caelestia invokes Omarchy's background switcher.

Super+Shift+Ctrl+Space opens the Caelestia Scheme Picker. Type a theme name to filter the catalogue, then use Up, Down and Enter to apply a theme. In Nexus, **Wallpaper & style → Colours** offers the same installed themes and marks the active theme. The swatches are read-only previews. A theme determines its light or dark mode as part of its palette. **Wallpapers** remains available in Nexus when Omarchy renders the background.

With the optional Python package `materialyoucolor` available, open **Colours → Dynamic Material 3**. Choose a mode and variant, then follow the wallpaper or choose a local image to preview. **Save theme** writes a named Omarchy theme. **Apply** creates and selects a generated theme, with a separate option to set the source image as wallpaper. **Restore previous theme** ends wallpaper following. Set `CAELESTIA_MATERIAL_PYTHON` in the shell's environment to use a Python interpreter from a virtual environment.

While Caelestia is active, the volume, speaker mute, microphone mute and display brightness keys drive its OSD. Volume and brightness step by 5 percentage points, Alt selects 1 point, and brightness uses 1-point steps near the minimum. Shift+brightness selects 1% or 100% on the focused monitor. Stopping the profile restores the original keybindings and OSD.

Both `notify-send` and `omarchy-notification-send` use the Caelestia cards. The right sidebar shows Caelestia's own history. Do Not Disturb suppresses popups while retaining history. Standard application action buttons work with live senders. Omarchy-specific `--exec` and `--action` hints require the native Omarchy server. The two shells keep separate histories.

Caelestia displays status icons from Quickshell's SystemTray model. The existing generic third-party widget menu can still open panels exposed by Omarchy.

Override a widget icon with a Material Symbols name in `~/.config/caelestia/omarchy-plugins.json`, for example `{"icons":{"example.widget":"extension"}}`.

While Caelestia is active, Print and Super+Ctrl+Alt+C freeze the screen and open Caelestia's AreaPicker. Drag to select a region, click a highlighted window, or press Escape to cancel. Omasnap opens the cropped image for annotation. Its Ctrl+C and Ctrl+S shortcuts copy and save the image. `picker open` and `picker openClip` on the shell's Quickshell IPC select from the live screen, and `picker openFreezeClip` copies a frozen selection directly. The integrated profile uses the installed `grim`, Omasnap and `wl-copy`.

Omarchy's capture menu still offers full-screen screenshots, OCR and QR. You can also use `omarchy capture screenshot fullscreen`, `omarchy capture text` and `omarchy capture qr` directly. The native screenshot bindings resume when Caelestia stops.

The Screen recorder card in Utilities uses Omarchy's recorder. Choose fullscreen or use Omarchy's picker for a window or region, with no audio, desktop audio, microphone, or both. If `OMARCHY_SCREENRECORD_USE_PORTAL=true`, the card opens the portal's picker. The card detects external recordings and lists the MP4 files in Omarchy's recording directory (`OMARCHY_SCREENRECORD_DIR` or the user's Videos directory). Omarchy's recorder has no pause command. The standalone recorder and independent scheme commands use the optional `caelestia` CLI.

Keep awake in Utilities controls the same `stay-awake` setting as Omarchy. Changes made in Omarchy or with `omarchy toggle idle stay-awake` and `omarchy toggle idle allow-idle` are reflected in Caelestia. Standalone Caelestia uses its Wayland idle inhibitor.

Open clipboard history with Super+Ctrl+V or the **Clipboard history** launcher action. Use Up and Down to select, Enter to copy, Ctrl+Delete to remove the selected entry, and Escape to close. Clear history asks for confirmation. The installed extension uses the native Omarchy plugin's history, preview rules and sensitive-copy exclusions. If another clipboard plugin is selected or the extension is unavailable, the shortcut opens the native picker.

Type `>omarchy` in the launcher to browse Omarchy categories, then add a search term to find system functions. The index includes Omarchy's menu translations and user entries from `~/.config/omarchy/extensions/omarchy-menu.jsonc`. Use Up and Down to move and Enter to select. Dynamic lists and rows subject to native visibility, availability or modifier checks continue in the Omarchy menu.

## Update and uninstall

```bash
./omarchy/update.sh
./omarchy/uninstall.sh
```

Update stages the build before stopping a managed Caelestia instance. It preserves the selection and restores the previous build if an active update fails to start. Uninstall removes the managed Lua block and user-local installation while preserving user edits, Caelestia settings, logs and backups.

The managed Omarchy post-update hook queues a compatibility check after `omarchy update` releases its lock, including the later AUR phase. If the installed build needs to be rebuilt, the hook stages a snapshot of the local checkout's committed HEAD. An incompatible build returns control to the native Omarchy profile and leaves the selected profile recorded for a later retry. The check and result are recorded in `${XDG_STATE_HOME:-~/.local/state}/omarchy-caelestia/post-update.log`.

Before downgrading to a revision without the clipboard extension, run `bash omarchy/clipboard.sh uninstall` from the current revision. Omarchy switches back to its built-in plugin and keeps its history.

See [AUDIT.md](AUDIT.md), [ROADMAP.md](ROADMAP.md), [COMPATIBILITY.md](COMPATIBILITY.md) and [BENCHMARKS.md](BENCHMARKS.md) for the environment, current work and test results.
