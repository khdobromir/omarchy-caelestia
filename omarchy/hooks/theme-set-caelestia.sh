#!/usr/bin/env bash
set -euo pipefail

# Omarchy 4.6 publishes its active theme and background under HOME.
exec python3 - "$HOME/.local/state/omarchy/current" "${XDG_STATE_HOME:-$HOME/.local/state}/omarchy-caelestia" "$@" <<'PYTHON'
import json
import os
import re
import shutil
import subprocess
import sys
import tempfile
import tomllib
from pathlib import Path

current, state = map(Path, sys.argv[1:3])


def write_if_changed(path, content):
    path.parent.mkdir(parents=True, exist_ok=True)
    if path.exists() and path.read_text() == content:
        return
    with tempfile.NamedTemporaryFile(mode="w", dir=path.parent, delete=False) as file:
        temporary = Path(file.name)
        try:
            file.write(content)
            file.close()
            os.replace(temporary, path)
        finally:
            temporary.unlink(missing_ok=True)


def make_scheme(t, theme_name):
    def rgb(h):
        if not isinstance(h, str) or not re.fullmatch(r"#?[0-9a-fA-F]{6}", h.strip()):
            raise ValueError(f"Invalid colour {h!r}")
        h = h.strip().lstrip("#")
        return tuple(int(h[i:i + 2], 16) for i in (0, 2, 4))

    def hx(c):
        return "".join(f"{round(v):02x}" for v in c)

    def mix(a, b, w):
        # w = share of b
        return tuple(x + (y - x) * w for x, y in zip(a, b))

    def lum(c):
        def ch(v):
            v /= 255
            return v / 12.92 if v <= 0.03928 else ((v + 0.055) / 1.055) ** 2.4
        r, g, b = map(ch, c)
        return 0.2126 * r + 0.7152 * g + 0.0722 * b

    def contrast(a, b):
        la, lb = sorted((lum(a), lum(b)), reverse=True)
        return (la + 0.05) / (lb + 0.05)

    bg = rgb(t.get("background", "#000000"))
    fg = rgb(t.get("foreground", "#ffffff"))
    names = ("black", "red", "green", "yellow", "blue", "magenta", "cyan", "white")
    defaults = [bg, rgb("#d05050"), rgb("#7cab67"), rgb("#e0c164"),
                rgb("#8888ff"), rgb("#a078cc"), rgb("#74b7bf"), fg]
    term = []
    for i, name in enumerate(names):
        value = t.get(f"color{i}", t.get(name))
        term.append(rgb(value) if value is not None else defaults[i])
    for i, name in enumerate(names):
        value = t.get(f"color{i + 8}", t.get(f"bright_{name}"))
        term.append(rgb(value) if value is not None else term[i])
    accent = rgb(t["accent"]) if "accent" in t else term[4]
    secondary = term[6]
    tertiary = term[5]
    error = term[1]
    success = term[2]
    light = lum(bg) > 0.4

    def on(c):
        return bg if contrast(c, bg) >= contrast(c, fg) else fg

    def role(prefix, c):
        cont = mix(c, bg, 0.65)
        return {
            prefix: c,
            f"on{prefix.capitalize()}": on(c),
            f"{prefix}Container": cont,
            f"on{prefix.capitalize()}Container": mix(c, fg, 0.6),
        }

    def fixed(prefix, c):
        cap = prefix.capitalize()
        return {
            f"{prefix}Fixed": mix(c, fg, 0.5),
            f"{prefix}FixedDim": c,
            f"on{cap}Fixed": bg,
            f"on{cap}FixedVariant": mix(c, bg, 0.6),
        }

    s = lambda w: mix(bg, fg, w)
    colours = {
        "primary_paletteKeyColor": accent,
        "secondary_paletteKeyColor": secondary,
        "tertiary_paletteKeyColor": tertiary,
        "neutral_paletteKeyColor": s(0.5),
        "neutral_variant_paletteKeyColor": s(0.45),
        "background": bg,
        "onBackground": fg,
        "surface": bg,
        "surfaceDim": bg if not light else s(0.08),
        "surfaceBright": s(0.20) if not light else bg,
        "surfaceContainerLowest": s(0.02),
        "surfaceContainerLow": s(0.05),
        "surfaceContainer": s(0.08),
        "surfaceContainerHigh": s(0.12),
        "surfaceContainerHighest": s(0.16),
        "onSurface": fg,
        "surfaceVariant": s(0.14),
        "onSurfaceVariant": s(0.75),
        "inverseSurface": fg,
        "inverseOnSurface": bg,
        "outline": s(0.5),
        "outlineVariant": s(0.25),
        "shadow": (0, 0, 0),
        "scrim": (0, 0, 0),
        "surfaceTint": accent,
        "inversePrimary": mix(accent, bg, 0.4),
        **role("primary", accent),
        **role("secondary", secondary),
        **role("tertiary", tertiary),
        **role("error", error),
        **role("success", success),
        **fixed("primary", accent),
        **fixed("secondary", secondary),
        **fixed("tertiary", tertiary),
    }
    colours = {k: hx(v) for k, v in colours.items()}
    colours.update({f"term{i}": hx(c) for i, c in enumerate(term)})

    return {
        "name": theme_name,
        "flavour": "omarchy",
        "mode": "light" if light else "dark",
        "variant": "omarchy",
        "colours": colours,
    }


def read_colours(path):
    with path.open("rb") as file:
        return tomllib.load(file)


def material_scheme(directory, name):
    try:
        data = json.loads((directory / "caelestia-material.json").read_text())
    except (OSError, ValueError):
        return None
    if not isinstance(data, dict) or data.get("format") != "caelestia-material-3":
        return None
    palette = data.get("colours")
    if not isinstance(palette, dict) or not {"primary", "surface", "outline"} <= palette.keys():
        return None
    if not all(isinstance(value, str) and re.fullmatch(r"[0-9a-fA-F]{6}", value) for value in palette.values()):
        return None
    if data.get("mode") not in ("light", "dark") or not isinstance(data.get("variant"), str):
        return None
    return {
        "name": name,
        "mode": data["mode"],
        "variant": data["variant"],
        "flavour": "omarchy",
        "colours": palette,
    }


def theme_palette(name, user, stock):
    for theme in (user, stock):
        palette = theme / "colors.toml"
        if palette.is_file():
            return material_scheme(theme, name) or make_scheme(read_colours(palette), name)

    for theme in (user, stock):
        config = theme / "alacritty.toml"
        if config.is_file():
            # The native converter writes colors.toml beside its input.
            with tempfile.TemporaryDirectory(prefix="caelestia-theme.") as temporary:
                work = Path(temporary)
                shutil.copyfile(config, work / config.name)
                subprocess.run(["omarchy-theme-colors-from-alacritty", temporary], check=True)
                return make_scheme(read_colours(work / "colors.toml"), name)
    return {}


def catalog():
    names = subprocess.check_output(["omarchy", "theme", "list", "--folders"], text=True).splitlines()
    themes = Path(os.environ.get("OMARCHY_PATH") or "/usr/share/omarchy") / "themes"
    custom = Path.home() / ".config/omarchy/themes"
    rows = []
    for name in dict.fromkeys(names):
        if not name or name.startswith(".") or "/" in name or re.search(r"<[^>]+>", name):
            continue
        try:
            palette = theme_palette(name, custom / name, themes / name)
        except (OSError, ValueError, subprocess.SubprocessError) as error:
            print(f"Omarchy theme preview {name!r}: {error}", file=sys.stderr)
            palette = {}
        label = name.replace("-", " ").title() if re.fullmatch(r"[a-z0-9-]+", name) else name
        rows.append({
            "name": name,
            "displayName": label,
            "flavour": "omarchy",
            "mode": palette.get("mode", ""),
            "colours": palette.get("colours"),
        })
    return rows


if sys.argv[3:] == ["--catalog"]:
    try:
        print(json.dumps(catalog()))
    except (OSError, subprocess.SubprocessError) as error:
        sys.exit(f"Omarchy theme catalogue: {error}")
    sys.exit(0)
if sys.argv[3:]:
    sys.exit("Usage: omarchy-theme-sync [--catalog]")

try:
    background = (current / "background").resolve(strict=True)
except FileNotFoundError:
    background = None
write_if_changed(state / "wallpaper/path.txt", f"{background}\n" if background else "")

try:
    name = (current / "theme.name").read_text().strip()
    scheme = material_scheme(current / "theme", name) or make_scheme(read_colours(current / "theme/colors.toml"), name)
except (OSError, ValueError) as error:
    sys.exit(f"Omarchy theme sync: {error}")
write_if_changed(state / "scheme.json", json.dumps(scheme, indent=2))
PYTHON
