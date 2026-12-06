#!/usr/bin/env python3
import os
import stat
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

    mode = stat.S_IMODE(path.stat().st_mode)
    with tempfile.NamedTemporaryFile(dir=path.parent, delete=False) as file:
        temporary = Path(file.name)
        try:
            file.write(after)
            file.close()
            temporary.chmod(mode)
            os.replace(temporary, path)
        finally:
            temporary.unlink(missing_ok=True)


try:
    result = update(Path(sys.argv[2]), sys.argv[1])
    if sys.argv[1] == "check":
        sys.exit(0 if result else 1)
except (OSError, ValueError) as error:
    sys.exit(str(error))
