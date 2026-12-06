#!/usr/bin/env python3
from __future__ import annotations

import argparse
import ctypes
import fcntl
import hashlib
import json
import os
import re
import subprocess
import sys
import tempfile
import uuid
from pathlib import Path
from types import SimpleNamespace

HOME = Path.home()
THEMES = HOME / ".config/omarchy/themes"
CURRENT = HOME / ".local/state/omarchy/current"
STATE = Path(os.environ.get("XDG_STATE_HOME") or HOME / ".local/state") / "omarchy-caelestia"
CACHE = Path(os.environ.get("XDG_CACHE_HOME") or HOME / ".cache") / "omarchy-caelestia/material-v1"
AUTO_FILE = STATE / "material.json"
MATERIAL_FILE = "caelestia-material.json"
FORMAT = "caelestia-material-3"
VARIANTS = ("tonalspot", "vibrant", "expressive", "fidelity", "content", "fruitsalad", "rainbow", "neutral", "monochrome")
VIDEO_SUFFIXES = {".mp4", ".m4v", ".mov", ".webm", ".mkv", ".avi"}
FALLBACK_SEED = 0xff6750a4


def atomic_json(path, value):
    path.parent.mkdir(parents=True, exist_ok=True)
    with tempfile.NamedTemporaryFile(mode="w", dir=path.parent, delete=False) as file:
        temporary = Path(file.name)
        try:
            json.dump(value, file, sort_keys=True)
            file.close()
            os.replace(temporary, path)
        finally:
            temporary.unlink(missing_ok=True)


def read_json(path, default=None):
    try:
        return json.loads(path.read_text())
    except (OSError, ValueError):
        return default


def source_key(image, fallback):
    if fallback and (image is None or image.suffix.lower() in VIDEO_SUFFIXES):
        return "video"
    with image.open("rb") as file:
        return hashlib.file_digest(file, "sha256").hexdigest()


def image_seed(image):
    from materialyoucolor.quantize import ImageQuantizeCelebi
    from score import Score

    def score(path):
        population = ImageQuantizeCelebi(str(path), 1, 128)
        if not population:
            raise ValueError(f"No pixels could be decoded from {path}")
        return Score.score(population)

    try:
        return score(image)
    except (RuntimeError, ValueError):
        # The native Celebi decoder does not handle every image format.
        with tempfile.TemporaryDirectory(prefix="caelestia-image.") as temporary:
            png = Path(temporary) / "image.png"
            subprocess.run(
                ["magick", f"{image}[0]", "-auto-orient", "-thumbnail", "512x512>", f"PNG24:{png}"],
                stdout=subprocess.DEVNULL, check=True, timeout=30,
            )
            return score(png)


def generate(image, mode, variant, key=None):
    from generator import gen_scheme
    from materialyoucolor.hct import Hct

    key = key or source_key(image, False)
    cache_file = CACHE / key / f"{mode}-{variant}.json"
    cached = read_json(cache_file)
    if cached:
        return cached

    seed_file = cache_file.parent / "seed.json"
    seed = read_json(seed_file)
    if seed is None:
        seed = FALLBACK_SEED if key == "video" else image_seed(image).to_int()
        atomic_json(seed_file, seed)

    colours = gen_scheme(SimpleNamespace(mode=mode, variant=variant, flavour="default"), Hct.from_int(seed))
    colours = {role: value.lower().zfill(6) for role, value in colours.items()}
    scheme = {
        "format": FORMAT,
        "mode": mode,
        "variant": variant,
        "seed": f"{seed & 0xffffff:06x}",
        "source": key,
        "colours": colours,
    }
    atomic_json(cache_file, scheme)
    return scheme


def current_theme():
    try:
        return (CURRENT / "theme.name").read_text().strip()
    except FileNotFoundError:
        return ""


def current_wallpaper():
    # Keep the symlink's media extension even if its resolved video target is missing.
    link = CURRENT / "background"
    try:
        return Path(os.readlink(link)) if link.is_symlink() else None
    except OSError:
        return None


def theme_name(name):
    name = name.strip()
    if not name or len(name.encode()) > 120 or name.startswith((".", "-")) or re.search(r"[/<>\x00-\x1f\x7f]", name):
        raise ValueError("Invalid theme name")
    return name


def native(arguments):
    subprocess.run(["omarchy", "theme", *arguments], stdout=sys.stderr, check=True)


def set_theme(name):
    environment = dict(os.environ, OMARCHY_THEME_SKIP_BACKGROUND="1")
    subprocess.run(["omarchy", "theme", "set", name], env=environment, stdout=sys.stderr, check=True)
    if current_theme() != name:
        raise RuntimeError(f"Omarchy did not activate theme {name!r}")


def rename_theme(source, destination, replace):
    # The Linux rename operation atomically publishes both palette files.
    # An existing user directory must never be overwritten, even if it is empty.
    rename = ctypes.CDLL(None, use_errno=True).renameat2
    flag = 2 if replace else 1  # RENAME_EXCHANGE or RENAME_NOREPLACE
    if rename(-100, os.fsencode(source), -100, os.fsencode(destination), flag) != 0:
        error = ctypes.get_errno()
        raise OSError(error, os.strerror(error), str(destination))


def write_theme(destination, scheme, owner=None):
    destination.mkdir()
    colours = scheme["colours"]
    roles = {
        "accent": "primary",
        "cursor": "onSurface",
        "foreground": "onSurface",
        "background": "surface",
        "selection": "secondaryContainer",
        "selection_background": "secondaryContainer",
        "selection_foreground": "onSecondaryContainer",
        "muted": "outline",
        "dark_background": "surfaceDim",
        "darker_background": "surfaceContainerLowest",
        "lighter_background": "surfaceContainerHigh",
        "dark_foreground": "outline",
        "light_foreground": "onSurfaceVariant",
        "bright_foreground": "onSurface",
        "orange": "peach",
        "brown": "peach",
        "purple": "term5",
        **{f"color{i}": f"term{i}" for i in range(16)},
    }
    for i, colour in enumerate(("black", "red", "green", "yellow", "blue", "magenta", "cyan", "white")):
        roles[colour] = f"term{i}"
        roles[f"bright_{colour}"] = f"term{i + 8}"
    palette = [f'mode = "{scheme["mode"]}"\n']
    palette.extend(f'{name} = "#{colours[role]}"\n' for name, role in roles.items())
    (destination / "colors.toml").write_text("".join(palette))
    if scheme["mode"] == "light":
        (destination / "light.mode").touch()
    atomic_json(destination / MATERIAL_FILE, dict(scheme, owner=owner))


def publish(name, scheme, apply=False, wallpaper=None, owner=None):
    THEMES.mkdir(parents=True, exist_ok=True)
    destination = THEMES / name
    old = read_json(destination / MATERIAL_FILE, {})
    replace = owner is not None and not destination.is_symlink() and old.get("owner") == owner
    if os.path.lexists(destination) and not replace:
        raise FileExistsError(f"Theme already exists: {name}")

    previous = current_theme() if apply else None
    if apply and not previous:
        raise RuntimeError("Omarchy has no active theme to restore")
    with tempfile.TemporaryDirectory(prefix=".caelestia-material-", dir=THEMES.parent) as temporary:
        stage = Path(temporary) / "theme"
        write_theme(stage, scheme, owner)
        rename_theme(stage, destination, replace)
        if not apply:
            return

        try:
            set_theme(name)
            if wallpaper:
                native(["bg", "set", str(wallpaper)])
        except (OSError, RuntimeError, subprocess.SubprocessError):
            if replace:
                rename_theme(stage, destination, True)
            if current_theme() == name:
                try:
                    set_theme(previous)
                except (OSError, RuntimeError, subprocess.SubprocessError) as error:
                    print(f"Could not restore theme {previous!r}: {error}", file=sys.stderr)
            # Retain the output of an explicitly named generation for inspection.
            raise


def automatic(operation, args):
    settings = read_json(AUTO_FILE)
    if operation == "auto-disable":
        if settings and current_theme() == settings["theme"]:
            set_theme(settings["previous"])
        AUTO_FILE.unlink(missing_ok=True)
        return
    if operation == "auto-refresh" and not settings:
        return

    active = current_theme()
    if settings and active != settings["theme"]:
        AUTO_FILE.unlink(missing_ok=True)
        settings = None
        if operation == "auto-refresh":
            return

    if operation == "auto-enable":
        if not settings:
            owner = uuid.uuid4().hex
            settings = {"theme": f"caelestia-wallpaper-{owner[:12]}", "previous": active, "owner": owner}
        settings.update(mode=args.mode, variant=args.variant)

    image = current_wallpaper()
    if image is not None and not image.is_absolute():
        image = CURRENT / image
    key = source_key(image, True)
    applied = read_json(THEMES / settings["theme"] / MATERIAL_FILE, {})
    if active != settings["theme"] or (key, settings["mode"], settings["variant"]) != (
        applied.get("source"), applied.get("mode"), applied.get("variant")
    ):
        scheme = generate(image, settings["mode"], settings["variant"], key)
        publish(settings["theme"], scheme, apply=True, owner=settings["owner"])
    if operation == "auto-enable":
        atomic_json(AUTO_FILE, settings)


def options():
    parser = argparse.ArgumentParser(description="Generate an Omarchy theme with the Caelestia Material 3 palette.")
    commands = parser.add_subparsers(dest="operation", required=True)
    for operation in ("check", "auto-refresh", "auto-disable"):
        commands.add_parser(operation)
    for operation in ("preview", "save", "apply", "auto-enable"):
        command = commands.add_parser(operation)
        if operation != "auto-enable":
            command.add_argument("image", type=Path)
        command.add_argument("--mode", choices=("dark", "light"), default="dark")
        command.add_argument("--variant", choices=VARIANTS, default="tonalspot")
        if operation in ("save", "apply"):
            command.add_argument("--name", type=theme_name, required=operation == "save")
        if operation == "apply":
            command.add_argument("--wallpaper", action="store_true")
    return parser.parse_args()


def main():
    args = options()
    if args.operation == "check":
        import generator
        import score
        return
    if args.operation == "preview":
        print(json.dumps(generate(args.image.resolve(strict=True), args.mode, args.variant), sort_keys=True))
        return

    STATE.mkdir(parents=True, exist_ok=True)
    with (STATE / "material.lock").open("a") as lock:
        fcntl.flock(lock, fcntl.LOCK_EX)
        if args.operation.startswith("auto-"):
            automatic(args.operation, args)
        else:
            image = args.image.resolve(strict=True)
            scheme = generate(image, args.mode, args.variant)
            name = args.name or f"caelestia-{args.variant}-{uuid.uuid4().hex[:12]}"
            apply = args.operation == "apply"
            publish(name, scheme, apply=apply, wallpaper=image if apply and args.wallpaper else None)
            print(name)


if __name__ == "__main__":
    try:
        main()
    except (ImportError, OSError, ValueError, RuntimeError, subprocess.SubprocessError) as error:
        sys.exit(f"Material 3: {error}")
