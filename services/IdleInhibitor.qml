pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import qs.utils

Singleton {
    id: root

    readonly property bool enabled: Omarchy.active ? Number.isFinite(omarchySince) : props.enabled
    readonly property date enabledSince: Omarchy.active ? new Date(omarchySince * 1000) : props.enabledSince
    readonly property bool pending: writer.running
    readonly property string indicatorDir: `${Paths.home}/.local/state/omarchy/indicators`
    property real omarchySince: NaN

    function setEnabled(value: bool): void {
        if (Omarchy.active)
            writer.exec(["omarchy", "toggle", "idle", value ? "stay-awake" : "allow-idle"]);
        else
            props.enabled = value;
    }

    PersistentProperties {
        id: props

        property bool enabled
        property date enabledSince

        onEnabledChanged: {
            if (enabled)
                enabledSince = new Date();
        }

        reloadableId: "idleInhibitor"
    }

    LazyLoader {
        active: !Omarchy.active

        IdleInhibitor {
            enabled: props.enabled
            window: PanelWindow {
                implicitWidth: 0
                implicitHeight: 0
                color: "transparent"
                mask: Region {}
            }
        }
    }

    FileView {
        id: stateDirectory

        path: Omarchy.active ? root.indicatorDir : ""
        watchChanges: Omarchy.active
        preload: false
        printErrors: false
        onFileChanged: refresh.restart()
    }

    Timer {
        id: refresh

        interval: 60
        onTriggered: {
            if (probe.running)
                restart();
            else
                probe.running = true;
        }
    }

    Process {
        id: probe

        running: Omarchy.active
        command: ["bash", "-c", '[[ -f "$1" ]] && stat -Lc %Y -- "$1"', "stay-awake", `${root.indicatorDir}/stay-awake`]
        stdout: StdioCollector { id: timestamp }
        onExited: code => {
            root.omarchySince = code === 0 ? Number(timestamp.text.trim()) : NaN;
            stateDirectory.reload();
        }
    }

    Process {
        id: writer

        onExited: refresh.restart()
    }

    IpcHandler {
        function isEnabled(): bool {
            return root.enabled;
        }

        function toggle(): void {
            if (Omarchy.active)
                writer.exec(["omarchy", "toggle", "idle", "toggle"]);
            else
                root.setEnabled(!root.enabled);
        }

        function enable(): void {
            root.setEnabled(true);
        }

        function disable(): void {
            root.setEnabled(false);
        }

        target: "idleInhibitor"
    }
}
