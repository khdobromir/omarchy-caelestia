pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import qs.utils

Singleton {
    id: root

    readonly property alias running: props.running
    readonly property alias paused: props.paused
    readonly property alias elapsed: props.elapsed
    readonly property bool canPause: !Omarchy.active
    readonly property bool portal: Omarchy.active && Quickshell.env("OMARCHY_SCREENRECORD_USE_PORTAL") === "true"
    readonly property bool busy: needsStart || needsStop || commandProc.running
    readonly property list<string> nativeCommand: ["setsid", "--fork", "--wait", "omarchy", "capture", "screenrecording"]
    property int refCount: 0
    property string recordingsDir: Omarchy.active ? (Quickshell.env("OMARCHY_SCREENRECORD_DIR") || Paths.videos) : Paths.recsdir
    property bool needsStart
    property list<string> startArgs
    property bool needsStop
    property bool needsPause

    function start(fullscreen: bool, audio: string): void {
        if (running || busy)
            return;
        if (Omarchy.active) {
            startArgs = [...nativeCommand];
            if (fullscreen && !portal)
                startArgs.push("--fullscreen");
            if (audio === "desktop" || audio === "both")
                startArgs.push("--with-desktop-audio");
            if (audio === "microphone" || audio === "both")
                startArgs.push("--with-microphone-audio");
        } else {
            const flags = (audio === "desktop" ? "s" : "") + (fullscreen ? "" : "r");
            startArgs = flags ? ["caelestia", "record", `-${flags}`] : ["caelestia", "record"];
        }
        needsStart = true;
        checkProc.running = true;
    }

    function stop(): void {
        if (busy)
            return;
        needsStop = true;
        checkProc.running = true;
    }

    function togglePause(): void {
        if (!canPause)
            return;
        needsPause = true;
        checkProc.running = true;
    }

    function syncOmarchy(active: bool, ageOutput: string): void {
        const [pid, age] = ageOutput.trim().split(/\s+/).map(Number);
        if (active !== props.running || (active && pid !== props.recordingPid)) {
            props.recordingPid = active ? pid : 0;
            props.elapsed = active && Number.isFinite(age) ? age : 0;
            props.startedAt = Date.now() - props.elapsed * 1000;
        }
        props.running = active;

        if (active && needsStop)
            commandProc.exec([...nativeCommand, "--stop-recording"]);
        else if (!active && needsStart)
            commandProc.exec(startArgs);
        needsStart = needsStop = false;
    }

    PersistentProperties {
        id: props

        property bool running: false
        property bool paused: false
        property real elapsed: 0 // Might get too large for int
        property real startedAt: 0
        property int recordingPid: 0

        reloadableId: "recorder"
    }

    Process {
        id: checkProc

        running: true
        command: Omarchy.active ? ["bash", "-c", 'omarchy capture screenrecording --status || exit; dir=${XDG_RUNTIME_DIR:-${XDG_STATE_HOME:-$HOME/.local/state}/omarchy}; if [[ -r "$dir/omarchy-screenrecord-pid" ]]; then read -r pid < "$dir/omarchy-screenrecord-pid" && ps -p "$pid" -o pid=,etimes=; fi; exit 0'] : ["pidof", "gpu-screen-recorder"]
        stdout: StdioCollector { id: statusOutput }
        onExited: code => { // qmllint disable signal-handler-parameters
            const running = code === 0;
            if (Omarchy.active) {
                root.syncOmarchy(running, statusOutput.text);
                return;
            }

            if (running && root.needsStop) {
                commandProc.exec(["caelestia", "record"]);
                props.running = false;
                props.paused = false;
            } else if (running && root.needsPause) {
                commandProc.exec(["caelestia", "record", "-p"]);
                props.paused = !props.paused;
            } else if (!running && root.needsStart) {
                commandProc.exec(root.startArgs);
                props.running = true;
                props.paused = false;
                props.elapsed = 0;
            } else if (running !== props.running && !commandProc.running) {
                // The recording was started/stopped outside the shell (e.g. via
                // keybind), or our command finished without reaching the optimistic state
                props.running = running;
                props.paused = false;
                props.elapsed = 0;
            }

            root.needsStart = false;
            root.needsStop = false;
            root.needsPause = false;
        }
    }

    Process {
        id: commandProc

        // The native command runs in its own session so it can finish after a shell restart.
        onExited: checkProc.running = true // qmllint disable signal-handler-parameters
    }

    Process {
        running: Omarchy.active && root.refCount > 0
        command: ["bash", "-c", '[[ ! -f ~/.config/user-dirs.dirs ]] || source ~/.config/user-dirs.dirs; printf "%s" "${OMARCHY_SCREENRECORD_DIR:-${XDG_VIDEOS_DIR:-$HOME/Videos}}"']
        stdout: StdioCollector {
            onStreamFinished: root.recordingsDir = text
        }
    }

    // Only poll while something is showing the state, i.e. the utilities drawer is open
    Timer {
        interval: 1000
        running: root.refCount > 0
        repeat: true
        triggeredOnStart: true

        onTriggered: checkProc.running = true
    }

    Connections {
        function onSecondsChanged(): void {
            if (Omarchy.active)
                props.elapsed = Math.floor((Date.now() - props.startedAt) / 1000);
            else
                props.elapsed++;
        }

        enabled: props.running && !props.paused
        target: Time // qmllint disable incompatible-type
    }
}
