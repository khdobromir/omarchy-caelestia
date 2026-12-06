pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import Caelestia
import Caelestia.I18n
import qs.utils

Singleton {
    id: root

    readonly property list<string> backend: [Quickshell.env("CAELESTIA_MATERIAL_PYTHON") || "python3", "-B", `${Paths.libdir}/material/material-theme.py`]
    property var settings
    readonly property bool automatic: !!settings?.theme
    readonly property bool busy: request.running
    readonly property bool checking: probe.running
    property bool available
    property bool refreshPending
    property string operation

    signal completed(string action, string result)
    signal failed(string message)

    function check(): void {
        probe.running = true;
    }

    function run(action: string, args: var): void {
        if (busy || (!available && action !== "auto-disable"))
            return;
        operation = action;
        request.command = [...backend, action, ...args];
        request.running = true;
    }

    function refresh(): void {
        if (!automatic)
            return;
        if (refreshProcess.running) {
            refreshPending = true;
            return;
        }
        refreshPending = false;
        refreshProcess.running = true;
    }

    onAutomaticChanged: if (automatic) refresh()

    FileView {
        path: Omarchy.active ? `${Omarchy.state}/material.json` : ""
        printErrors: false
        watchChanges: Omarchy.active
        onLoaded: {
            try {
                root.settings = JSON.parse(text());
            } catch (_) {
                root.settings = null;
            }
        }
        onLoadFailed: root.settings = null
        onFileChanged: reload()
    }

    Connections {
        function onActualCurrentChanged(): void { root.refresh(); }

        target: root.automatic ? Wallpapers : null
    }

    Connections {
        function onSchemeChanged(): void { root.refresh(); }

        target: root.automatic ? Colours : null
    }

    Process {
        id: probe

        command: [...root.backend, "check"]
        onExited: exitCode => root.available = exitCode === 0
    }

    Process {
        id: request

        stdout: StdioCollector { id: result }
        stderr: StdioCollector { id: diagnostics }
        onExited: exitCode => {
            if (exitCode === 0)
                root.completed(root.operation, result.text.trim());
            else
                root.failed(diagnostics.text.trim().split("\n").pop() || Tr.tr("Material 3 operation failed"));
        }
    }

    Process {
        id: refreshProcess

        command: [...root.backend, "auto-refresh"]
        stderr: StdioCollector { id: refreshDiagnostics }
        onExited: exitCode => {
            if (exitCode !== 0)
                console.warn(refreshDiagnostics.text.trim());
            if (root.refreshPending)
                Qt.callLater(root.refresh);
        }
    }
}
