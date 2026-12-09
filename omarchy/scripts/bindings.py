#!/usr/bin/env python3
import os
import shutil
import stat
import subprocess
import sys
import tempfile
from pathlib import Path

START = "-- BEGIN OMARCHY-CAELESTIA: launcher"
END = "-- END OMARCHY-CAELESTIA: launcher"
BLOCK = f"""{START}
do
  local controller = '"$HOME/.local/bin/omarchy-caelestia-toggle"'
  o.rebind("SUPER + SPACE", "Launcher", "if [ -x " .. controller .. " ]; then " .. controller .. " launcher; else omarchy-menu toggle root; fi")
  o.bind("SUPER + ALT + F12", "Toggle Caelestia", controller .. " toggle")
  o.exec_on_start(controller .. " start")
end
{END}
""".encode()


def update(path, action):
    if path.is_symlink() or not path.is_file():
        raise ValueError(f"Expected a regular Hyprland bindings file: {path}")
    before = path.read_bytes()
    markers = before.count(START.encode()), before.count(END.encode())
    if action == "check":
        return markers == (1, 1) and b"\n" + BLOCK in before
    if markers == (0, 0):
        if action == "remove":
            return
        after = before + b"\n" + BLOCK
    elif markers == (1, 1) and BLOCK in before:
        if action == "install":
            return
        if b"\n" + BLOCK not in before:
            raise ValueError("Caelestia bindings block is missing its opening newline.")
        after = before.replace(b"\n" + BLOCK, b"", 1)
    else:
        raise ValueError("Caelestia bindings block is modified or from the previous installer.")

    replace(path, after)


def replace(path, contents):
    mode = stat.S_IMODE(path.stat().st_mode)
    with tempfile.NamedTemporaryFile(dir=path.parent, delete=False) as file:
        temporary = Path(file.name)
        try:
            file.write(contents)
            file.close()
            temporary.chmod(mode)
            os.replace(temporary, path)
        finally:
            temporary.unlink(missing_ok=True)


def reload_bindings():
    reply = subprocess.check_output(["hyprctl", "reload", "config-only"], text=True).strip()
    if reply != "ok":
        raise ValueError(f"Hyprland refused to reload the bindings: {reply}")
    errors = subprocess.check_output(["hyprctl", "configerrors"], text=True).strip()
    if errors:
        raise ValueError(errors)


def repair(path, backups):
    backups.mkdir(parents=True, exist_ok=True)
    if path.is_symlink() or not path.is_file():
        raise ValueError(f"Expected a regular Hyprland bindings file: {path}")
    before = path.read_bytes()
    with tempfile.TemporaryDirectory(dir=backups) as directory:
        staged = Path(directory) / "bindings.lua"
        shutil.copy2(path, staged)
        if staged.read_bytes() != before:
            raise ValueError("Hyprland bindings changed while preparing the repair.")
        update(staged, "install")
        after = staged.read_bytes()
        if after == before:
            return
        subprocess.run(["luac", "-p", staged], check=True)
        with tempfile.NamedTemporaryFile(dir=backups, prefix="bindings.lua.", delete=False) as backup:
            backup.write(before)
        if path.is_symlink() or path.read_bytes() != before:
            raise ValueError("Hyprland bindings changed while preparing the repair.")
        replace(path, after)
        try:
            reload_bindings()
        except (OSError, ValueError, subprocess.SubprocessError):
            if not path.is_symlink() and path.read_bytes() == after:
                replace(path, before)
                reload_bindings()
            raise


try:
    action, path = sys.argv[1], Path(sys.argv[2])
    if action == "repair":
        repair(path, Path(sys.argv[3]))
    elif action == "check":
        result = update(path, action)
        sys.exit(0 if result else 1)
    else:
        update(path, action)
except (OSError, ValueError, subprocess.SubprocessError) as error:
    sys.exit(str(error))
