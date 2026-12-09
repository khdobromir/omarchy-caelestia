#!/usr/bin/env python3
import os
import signal
import subprocess
import sys
import tempfile
import time
import unittest
from pathlib import Path

RUNNER = Path(__file__).resolve().parents[1] / "scripts/build.py"


class ThermalTests(unittest.TestCase):
    def setUp(self):
        fixture = tempfile.TemporaryDirectory()
        self.addCleanup(fixture.cleanup)
        self.root = Path(fixture.name)
        sensor = self.root / "hwmon/hwmon37"
        sensor.mkdir(parents=True)
        (sensor / "name").write_text("k10temp\n")
        (sensor / "temp1_label").write_text("Tctl\n")
        self.temp = sensor / "temp1_input"
        self.temp.write_text("47000\n")
        self.events = self.root / "events"
        self.log = self.root / "log"
        self.env = {
            **os.environ,
            "PATH": f"{self.root}:{os.environ['PATH']}",
            "FIXTURE": str(self.root),
            "CAELESTIA_HWMON_ROOT": str(sensor.parent),
            "CAELESTIA_COOL_TIMEOUT": "4",
            "CMAKE_BUILD_PARALLEL_LEVEL": "12",
            "MAKEFLAGS": "-j12",
        }
        self.stub("systemd-run", "exit 1\n")
        self.stub("cmake", '''
printf '%s jobs=%s make=%s\\n' "$*" "$CMAKE_BUILD_PARALLEL_LEVEL" "$MAKEFLAGS" >>"$FIXTURE/events"
if [[ $1 == --build && -f $FIXTURE/block ]]; then
    rm "$FIXTURE/block"
    sleep 60 &
    echo "$!" >"$FIXTURE/child"
    wait
fi
''')

    def stub(self, name, content):
        path = self.root / name
        path.write_text("#!/bin/bash\nset -eu\n" + content)
        path.chmod(0o755)

    def start(self):
        with self.log.open("w") as log:
            process = subprocess.Popen(
                [sys.executable, "-u", RUNNER, self.root, self.root / "release", "fixture"],
                stdout=log, stderr=subprocess.STDOUT, env=self.env,
            )
        self.addCleanup(self.stop, process)
        return process

    @staticmethod
    def stop(process):
        if process.poll() is None:
            process.terminate()
            process.wait(timeout=10)

    def until(self, condition):
        deadline = time.monotonic() + 10
        while not condition():
            self.assertLess(time.monotonic(), deadline, self.log.read_text())
            time.sleep(0.03)

    def result(self, process, expected):
        self.assertEqual(process.wait(timeout=15), expected, self.log.read_text())

    def test_missing_and_invalid_sensor_use_one_job(self):
        for value in (None, "nonsense\n"):
            if value is None:
                self.temp.unlink()
            else:
                self.temp.write_text(value)
            self.result(self.start(), 0)
            self.assertIn("temperature control unavailable", self.log.read_text())
        self.assertIn("--parallel 1 jobs=1 make=-j1", self.events.read_text())

    def test_hot_start_waits_for_hysteresis(self):
        self.temp.write_text("85000\n")
        process = self.start()
        self.until(lambda: "Cooling" in self.log.read_text())
        self.temp.write_text("79000\n")
        time.sleep(2.1)
        self.assertFalse(self.events.exists())
        self.temp.write_text("75000\n")
        self.result(process, 0)
        self.assertIn("--parallel 2 jobs=2 make=-j2", self.events.read_text())

    def test_hot_start_times_out_and_critical_start_refuses(self):
        self.temp.write_text("85000\n")
        self.result(self.start(), 75)
        self.assertIn("Cooling timed out", self.log.read_text())
        self.temp.write_text("90000\n")
        self.result(self.start(), 75)
        self.assertIn("critical threshold", self.log.read_text())
        self.assertFalse(self.events.exists())

    def test_warm_build_cancels_then_retries_clean(self):
        (self.root / "block").touch()
        process = self.start()
        self.until(lambda: (self.root / "child").exists())
        self.temp.write_text("86000\n")
        self.until(lambda: "Cooling" in self.log.read_text())
        self.temp.write_text("75000\n")
        self.result(process, 0)
        builds = [line for line in self.events.read_text().splitlines() if line.startswith("--build")]
        self.assertEqual(len(builds), 2)
        self.assertNotEqual(builds[0].split()[1], builds[1].split()[1])
        self.assertIn("peak CPU 86.0", self.log.read_text())

    def test_critical_build_and_user_interrupt_stop_descendants(self):
        for temperature, interrupted, expected in (("90000\n", False, 75), ("47000\n", True, 143)):
            self.temp.write_text("47000\n")
            (self.root / "child").unlink(missing_ok=True)
            (self.root / "block").touch()
            process = self.start()
            self.until(lambda: (self.root / "child").exists())
            self.temp.write_text(temperature)
            if interrupted:
                process.send_signal(signal.SIGTERM)
            self.result(process, expected)
            self.assertNotIn("--install", self.events.read_text())
            pid = (self.root / "child").read_text().strip()
            stat = Path(f"/proc/{pid}/stat")
            self.assertTrue(not stat.exists() or ") Z " in stat.read_text())


if __name__ == "__main__":
    unittest.main()
