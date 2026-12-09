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

The managed Omarchy post-update hook waits for the update lock to be released after pacman hooks, migrations, mise, AUR and the reboot prompt. It checks the running session and installed libraries. Omarchy, Hyprland, Quickshell and runtime-only Qt updates can pass without rebuilding or restarting Caelestia. A native dependency change or a failed library check triggers a clean staged build from the local checkout's committed HEAD. Missing managed Hyprland bindings can be repaired separately with a backup. A failed or deferred build keeps the pending check available for retry and preserves the previous installation.

```bash
worker="${XDG_DATA_HOME:-$HOME/.local/share}/omarchy-caelestia/lib/caelestia/omarchy-caelestia-post-update"
"$worker" --dry-run  # Show the package, library and bindings plan without writing state
"$worker" --check    # Run the check in the current Hyprland session
```

The check logs its result to `${XDG_STATE_HOME:-~/.local/state}/omarchy-caelestia/post-update.log`. At the start of the next check, a log of 1 MiB or more is rotated to `post-update.log.1`. Build output includes the duration and status of each phase, CPU time, maximum child RSS and sampled CPU temperature. A thermal deferral returns status 75.

| Environment variable | Default | Effect |
| --- | ---: | --- |
| `CAELESTIA_BUILD_JOBS` | 2 | CMake and Ninja job limit, from 1 to 4. Qt autogen uses one worker. |
| `CAELESTIA_CPU_QUOTA` | 100 | Percent of one logical CPU in a transient systemd user scope, from 25 to 200. If the quota cannot be verified, CPU affinity limits the build to one logical CPU at the default setting. |
| `CAELESTIA_TEMP_RESUME` / `CAELESTIA_TEMP_START` | 75 / 80 °C | At the start threshold, wait until the resume threshold. |
| `CAELESTIA_TEMP_PAUSE` / `CAELESTIA_TEMP_ABORT` | 85 / 90 °C | At 85 °C, terminate the current staged build and allow one clean retry after cooling. At 90 °C, defer the build. |
| `CAELESTIA_COOL_TIMEOUT` | 300 | Seconds per cooling wait, from 1 to 1800. |

Export overrides in the environment that launches the installer or Omarchy update. The build sets its own `MAKEFLAGS` and `CMAKE_BUILD_PARALLEL_LEVEL`, runs at nice +10 and uses best-effort I/O priority 7. When no reliable CPU sensor is available at startup, it logs the condition and uses one job with at most a one-CPU budget. Losing a sensor during a monitored build defers it. Thermal limits must satisfy `resume < start <= pause < abort`, with an abort threshold up to 94 °C. These are sampled software limits for Caelestia's staged build. Omarchy and package transactions retain their own execution policy.

### Applying and rolling back the guarded updater

Commit the reviewed project changes locally before applying them. The hook rebuilds from committed source and defers if HEAD predates the guarded installer.

From the project checkout, back up the managed user installation and run the guarded update while Omarchy is idle.

```bash
data="${XDG_DATA_HOME:-$HOME/.local/share}"
backup=$(mktemp -d "${XDG_STATE_HOME:-$HOME/.local/state}/caelestia-before-update.XXXXXXXX") &&
    cp -a -- "$data/omarchy-caelestia" "$backup/prefix" &&
    printf 'Rollback copy: %s\n' "$backup/prefix" &&
    ./omarchy/update.sh --skip-deps
```

The explicit installer starts a fresh staged build. If staging fails, it keeps the prior release. An interrupted swap with only `omarchy-caelestia.previous` left is recovered by the next manual update. If both directories are present after a hard interruption, keep both for recovery. To roll back a completed update while Omarchy is idle, stop the managed profile with `omarchy-caelestia-toggle stop`, move the current managed prefix to a free sibling path, then restore the saved prefix to `$data/omarchy-caelestia`. The managed hook and launcher symlinks use that stable path. To suspend an older updater upon rollback, use its `--unregister` option and move any `post-update.pending` marker from the project state directory into the backup. Then use `omarchy-caelestia-toggle on` if the profile was previously active.

Before downgrading to a revision without the clipboard extension, run `bash omarchy/clipboard.sh uninstall` from the current revision. Omarchy switches back to its built-in plugin and keeps its history.

See [AUDIT.md](AUDIT.md), [ROADMAP.md](ROADMAP.md), [COMPATIBILITY.md](COMPATIBILITY.md) and [BENCHMARKS.md](BENCHMARKS.md) for the environment, current work and test results.
