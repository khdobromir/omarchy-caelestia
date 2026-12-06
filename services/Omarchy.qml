pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import qs.utils

Singleton {
    id: root

    readonly property bool active: Quickshell.env("CAELESTIA_OMARCHY") === "1"
    readonly property string state: `${Paths.stateHome}/omarchy-caelestia`
    readonly property string currentTheme: `${Paths.home}/.local/state/omarchy/current`

    signal clipboardRequested

    Component.onCompleted: {
        if (root.active)
            Qt.callLater(() => MaterialThemes);
    }

    FileView {
        path: root.active ? root.currentTheme : ""
        preload: false
        watchChanges: root.active
        printErrors: false
        onFileChanged: syncDelay.restart()
    }

    FileView {
        path: root.active ? `${root.currentTheme}/theme.name` : ""
        preload: false
        watchChanges: root.active
        printErrors: false
        onFileChanged: syncDelay.restart()
    }

    Timer {
        id: syncDelay

        interval: 100
        onTriggered: {
            if (sync.running)
                restart();
            else
                sync.running = true;
        }
    }

    Process {
        id: sync

        command: [`${Paths.libdir}/omarchy-theme-sync`]
        Component.onCompleted: running = root.active
    }

    LazyLoader {
        active: root.active

        IpcHandler {
            function lock(): void {
                Quickshell.execDetached(["omarchy", "system", "lock"]);
            }

            target: "lock"
        }
    }
}
