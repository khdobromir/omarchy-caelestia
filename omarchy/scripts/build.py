#!/usr/bin/env python3
"""Run the disposable CMake stage with a CPU budget and thermal checks."""
import os
import resource
import shutil
import signal
import subprocess
import sys
import tempfile
import time
from pathlib import Path

POLL_SECONDS = 2
DEFERRED = 75
interrupted = 0


class Deferred(Exception):
    pass


class Warm(Exception):
    pass


def setting(name, default, minimum, maximum):
    value = int(os.environ.get(name, default))
    if not minimum <= value <= maximum:
        raise ValueError(f"{name} must be between {minimum} and {maximum}")
    return value


def temperature_sensor():
    root = Path(os.environ.get("CAELESTIA_HWMON_ROOT", "/sys/class/hwmon"))
    for driver, label in (("k10temp", "Tctl"), ("coretemp", "Package id 0")):
        for device in root.glob("hwmon*"):
            try:
                if (device / "name").read_text().strip() != driver:
                    continue
                for candidate in device.glob("temp*_label"):
                    if candidate.read_text().strip() == label:
                        return candidate.with_name(candidate.name.replace("_label", "_input"))
            except OSError:
                continue
    return None


def handle_signal(number, _frame):
    global interrupted
    interrupted = number


def check_signal():
    if interrupted:
        raise InterruptedError(f"Signal {interrupted} received")


def stop_group(process):
    try:
        os.killpg(process.pid, signal.SIGTERM)
    except ProcessLookupError:
        pass
    try:
        process.wait(timeout=3)
    except subprocess.TimeoutExpired:
        pass
    try:
        os.killpg(process.pid, signal.SIGKILL)
    except ProcessLookupError:
        pass
    process.wait()


class Build:
    def __init__(self):
        self.resume = 1000 * setting("CAELESTIA_TEMP_RESUME", 75, 35, 91)
        self.start = 1000 * setting("CAELESTIA_TEMP_START", 80, 36, 92)
        self.pause = 1000 * setting("CAELESTIA_TEMP_PAUSE", 85, 37, 93)
        self.abort = 1000 * setting("CAELESTIA_TEMP_ABORT", 90, 38, 94)
        if not self.resume < self.start <= self.pause < self.abort:
            raise ValueError("Temperature limits must satisfy resume < start <= pause < abort")
        self.timeout = setting("CAELESTIA_COOL_TIMEOUT", 300, 1, 1800)
        self.jobs = setting("CAELESTIA_BUILD_JOBS", 2, 1, 4)
        self.quota = setting("CAELESTIA_CPU_QUOTA", 100, 25, 200)
        self.sensor = temperature_sensor()
        self.peak = None

    def temperature(self):
        try:
            value = int(self.sensor.read_text()) if self.sensor is not None else None
        except (OSError, ValueError):
            return None
        if value is None or not 10000 <= value <= 125000:
            return None
        self.peak = value if self.peak is None else max(self.peak, value)
        return value

    def reliable_temperature(self):
        value = self.temperature()
        if value is None and self.peak is not None:
            raise Deferred("CPU temperature sensor became unreadable")
        if value is not None and value >= self.abort:
            raise Deferred(f"CPU {value / 1000:.1f} °C reached the critical threshold")
        return value

    def cool(self):
        print(f"Cooling: waiting for CPU <= {self.resume / 1000:g} °C (up to {self.timeout}s)")
        deadline = time.monotonic() + self.timeout
        while True:
            check_signal()
            value = self.reliable_temperature()
            if value is not None and value <= self.resume:
                return
            remaining = deadline - time.monotonic()
            if remaining <= 0:
                raise Deferred("Cooling timed out")
            time.sleep(min(POLL_SECONDS, remaining))

    def resources(self):
        if self.reliable_temperature() is None:
            self.jobs = 1
            self.quota = min(self.quota, 100)
            print("CPU temperature control unavailable; using one build job")
        else:
            print(f"CPU temperature sensor: {self.sensor}")
        cpus = sorted(os.sched_getaffinity(0))
        self.jobs = min(self.jobs, len(cpus))
        self.command = ["nice", "-n", "10", "ionice", "-c", "2", "-n", "7"]
        scope = ["systemd-run", "--user", "--scope", "--quiet", "-p", f"CPUQuota={self.quota}%"]
        quota_probe = 'IFS=: read -r hierarchy controllers group </proc/self/cgroup; ' \
                      '[[ $hierarchy == 0 ]] && cat "/sys/fs/cgroup$group/cpu.max"'
        try:
            probe = subprocess.run([*scope, "bash", "-c", quota_probe], timeout=3, stdin=subprocess.DEVNULL,
                                   stdout=subprocess.PIPE, stderr=subprocess.DEVNULL, text=True, check=True)
            maximum, period = map(int, probe.stdout.split())
            has_scope = 0 < maximum * 100 <= period * self.quota
        except (OSError, ValueError, subprocess.SubprocessError):
            has_scope = False
        if has_scope:
            self.command = [*scope, *self.command]
            limit = f"systemd CPUQuota={self.quota}%"
        else:
            count = min(self.jobs, (self.quota + 99) // 100)
            self.command += ["taskset", "-c", ",".join(map(str, cpus[:count]))]
            limit = f"systemd scope unavailable, restricted to {count} logical CPU(s)"
        self.env = {**os.environ, "MAKEFLAGS": f"-j{self.jobs}",
                    "CMAKE_BUILD_PARALLEL_LEVEL": str(self.jobs)}
        print(f"{limit}, jobs={self.jobs}, nice=10, best-effort I/O priority=7")

    def step(self, label, command):
        check_signal()
        start_temp = self.reliable_temperature()
        if start_temp is not None and start_temp >= self.start:
            self.cool()
            start_temp = self.reliable_temperature()
        print(f"{label} started, CPU {format_temperature(start_temp)}")
        started = time.monotonic()
        process = subprocess.Popen([*self.command, *command], env=self.env, start_new_session=True)
        try:
            while True:
                check_signal()
                value = self.reliable_temperature()
                if value is not None and value >= self.pause:
                    raise Warm(f"CPU {value / 1000:.1f} °C reached the stop threshold during {label}")
                try:
                    code = process.wait(POLL_SECONDS)
                    break
                except subprocess.TimeoutExpired:
                    continue
            check_signal()
            self.reliable_temperature()
            if code:
                raise subprocess.CalledProcessError(code, command)
        except (Deferred, Warm, InterruptedError, subprocess.CalledProcessError):
            stop_group(process)
            raise
        finally:
            print(f"{label} ended after {time.monotonic() - started:.1f}s, "
                  f"CPU {format_temperature(self.temperature())}, status {process.returncode}")

    def run(self, source, release, revision):
        self.resources()
        for attempt in range(2):
            try:
                with tempfile.TemporaryDirectory(prefix="build-", dir=release.parent) as build:
                    self.step("Configure", [
                        "cmake", "-S", source, "-B", build, "-G", "Ninja", "-DCMAKE_BUILD_TYPE=Release",
                        f"-DGIT_REVISION={revision}", "-DCMAKE_AUTOGEN_PARALLEL=1", "-DCMAKE_INSTALL_MESSAGE=NEVER",
                        "-DENABLE_MODULES=extras;plugin;shell", "-DINSTALL_LIBDIR=lib/caelestia",
                        "-DINSTALL_QMLDIR=lib/qt6/qml", "-DINSTALL_QSCONFDIR=etc/xdg/quickshell/caelestia",
                    ])
                    self.step("Build", ["cmake", "--build", build, "--parallel", str(self.jobs)])
                    self.step("Stage install", ["cmake", "--install", build, "--prefix", release])
                return
            except Warm as error:
                print(error)
                if attempt:
                    raise Deferred("Build reached the stop threshold again") from error
                if release.exists():
                    shutil.rmtree(release)
                self.cool()
                print("CPU cooled; retrying the disposable build once")


def format_temperature(value):
    return "unavailable" if value is None else f"{value / 1000:.1f} °C"


def main(source, release, revision):
    for signum in (signal.SIGHUP, signal.SIGINT, signal.SIGTERM):
        signal.signal(signum, handle_signal)
    try:
        build = Build()
    except ValueError as error:
        print(error, file=sys.stderr)
        return 2
    try:
        build.run(source, Path(release), revision)
    except Deferred as error:
        print(f"Build deferred: {error}", file=sys.stderr)
        return DEFERRED
    except InterruptedError as error:
        print(error, file=sys.stderr)
        return 128 + interrupted
    except subprocess.CalledProcessError as error:
        print(f"{error.cmd[0]} failed with status {error.returncode}", file=sys.stderr)
        return error.returncode if error.returncode > 0 else 128 - error.returncode
    except OSError as error:
        print(error, file=sys.stderr)
        return 1
    finally:
        usage = resource.getrusage(resource.RUSAGE_CHILDREN)
        print(f"Build children CPU {usage.ru_utime + usage.ru_stime:.2f}s, "
              f"max RSS {usage.ru_maxrss} KiB, peak CPU {format_temperature(build.peak)}")
    return 0


if __name__ == "__main__":
    sys.exit(main(*sys.argv[1:]))
