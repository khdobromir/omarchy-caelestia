pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import qs.services

Scope {
    id: root

    property ShellScreen screen

    function toggle(): void {
        if (panel.activeAsync) {
            panel.activeAsync = false;
        } else {
            screen = ShellState.forActive()?.modelData ?? null;
            panel.activeAsync = screen !== null;
        }
    }

    LazyLoader {
        id: panel

        ClipboardWindow {
            screen: root.screen
            onDismissed: panel.activeAsync = false
        }
    }

    Connections {
        target: Omarchy
        function onClipboardRequested(): void { root.toggle(); }
    }

    IpcHandler {
        enabled: Omarchy.active
        target: "clipboard"
        function toggle(): void { root.toggle(); }
    }
}
