pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Caelestia
import Caelestia.I18n
import qs.components
import qs.components.effects
import qs.services
import qs.utils

MouseArea {
    id: root

    required property LazyLoader loader
    required property ShellScreen screen

    property bool onClient
    property bool captureLiveFrame
    property bool saving
    property string capturedPath
    readonly property string runtime: Quickshell.env("XDG_RUNTIME_DIR") || Paths.cache
    readonly property string tempBase: `${runtime}/caelestia-picker-${Quickshell.processId}-${Date.now()}-${encodeURIComponent(screen.name)}`
    readonly property url frozenFile: Qt.resolvedUrl(`${tempBase}-frozen.png`)
    readonly property url croppedFile: Qt.resolvedUrl(`${tempBase}.png`)
    readonly property bool frozenReady: Omarchy.active ? frozenImage.status === Image.Ready : (screencopy.item?.hasContent ?? false)
    readonly property bool selectionVisible: loader.freeze ? frozenReady : !loader.capturing || capturedPath !== ""

    property real realBorderWidth: onClient ? (Hypr.options["general:border_size"] ?? 1) : 2
    property real realRounding: onClient ? (Hypr.options["decoration:rounding"] ?? 0) : 0

    property real ssx
    property real ssy

    property real sx: 0
    property real sy: 0
    property real ex: screen.width
    property real ey: screen.height

    property real rsx: Math.min(sx, ex)
    property real rsy: Math.min(sy, ey)
    property real sw: Math.abs(sx - ex)
    property real sh: Math.abs(sy - ey)

    property list<var> clients: {
        const mon = Hypr.monitorFor(screen);
        if (!mon)
            return [];

        const special = mon.lastIpcObject?.specialWorkspace;
        const wsId = special?.name ? special.id : mon.activeWorkspace?.id;
        if (wsId === undefined)
            return [];

        return Hypr.toplevelsForWs(wsId).sort((a, b) => {
            // Pinned first, then fullscreen, then floating, then any other
            const ac = a?.lastIpcObject;
            const bc = b?.lastIpcObject;
            if (!ac || !bc)
                return !ac - !bc; // Missing IPC last
            return (bc.pinned - ac.pinned) || ((bc.fullscreen !== 0) - (ac.fullscreen !== 0)) || (bc.floating - ac.floating);
        });
    }

    function checkClientRects(x: real, y: real): void {
        for (const client of clients) {
            if (!client)
                continue;

            const ipc = client.lastIpcObject;
            if (!ipc?.at || !ipc?.size)
                continue;

            let {
                at: [cx, cy],
                size: [cw, ch]
            } = ipc;
            cx -= screen.x;
            cy -= screen.y;
            if (cx <= x && cy <= y && cx + cw >= x && cy + ch >= y) {
                onClient = true;
                sx = cx;
                sy = cy;
                ex = cx + cw;
                ey = cy + ch;
                return;
            }
        }
        if (onClient) {
            onClient = false;
            sx = screen.width / 2 - 100;
            sy = screen.height / 2 - 100;
            ex = screen.width / 2 + 100;
            ey = screen.height / 2 + 100;
        }
    }

    function save(): void {
        const left = Math.max(0, Math.ceil(Math.min(sx, ex)));
        const top = Math.max(0, Math.ceil(Math.min(sy, ey)));
        const right = Math.min(screen.width, Math.floor(Math.max(sx, ex)));
        const bottom = Math.min(screen.height, Math.floor(Math.max(sy, ey)));
        if (right <= left || bottom <= top) {
            closeAnim.start();
            return;
        }

        saving = true;
        if (Omarchy.active && !loader.freeze) {
            const geometry = `${screen.x + left},${screen.y + top} ${right - left}x${bottom - top}`;
            capture.exec(["grim", "-g", geometry, CUtils.toLocalFile(croppedFile)]);
            return;
        }

        const source = Omarchy.active ? frozenImage : screencopy.item;
        CUtils.saveItem(source, croppedFile, Qt.rect(left, top, right - left, bottom - top), path => {
            root.capturedPath = path;
            closeAnim.start();
        }, () => root.captureFailed());
    }

    function captureFailed(): void {
        CUtils.deleteFile(croppedFile);
        Toaster.toast(Tr.tr("Screenshot failed"), Tr.tr("Could not capture the selected area"), "screenshot", Toast.Error);
        closeAnim.start();
    }

    function deliver(): void {
        if (!capturedPath)
            return;
        const command = loader.clipboardOnly ? ["bash", "-c",
            'file=$1; trap \'rm -f -- "$file"\' EXIT; wl-copy --type image/png < "$file" && notify-send -a Caelestia "$2" "$3"',
            "capture", capturedPath, Tr.tr("Screenshot taken"), Tr.tr("Screenshot copied to clipboard")]
            : ["bash", "-c", 'file=$1; shift; trap \'rm -f -- "$file"\' EXIT; "$@"', "capture", capturedPath,
                ...(Omarchy.active ? ["omasnap", "--file", capturedPath] : ["swappy", "-f", capturedPath])];
        Quickshell.execDetached(command);
    }

    onClientsChanged: checkClientRects(mouseX, mouseY)

    anchors.fill: parent
    opacity: 0
    hoverEnabled: true
    cursorShape: Qt.CrossCursor

    Component.onCompleted: {
        Hypr.extras.refreshOptions();

        // Break binding if frozen
        if (loader.freeze) {
            clients = clients;
            if (Omarchy.active)
                capture.exec(["grim", "-o", screen.name, CUtils.toLocalFile(frozenFile)]);
        }

        opacity = 1;

        const ipc = clients[0]?.lastIpcObject;
        if (ipc?.at && ipc?.size) {
            const cx = ipc.at[0] - screen.x;
            const cy = ipc.at[1] - screen.y;
            onClient = true;
            sx = cx;
            sy = cy;
            ex = cx + ipc.size[0];
            ey = cy + ipc.size[1];
        } else {
            sx = screen.width / 2 - 100;
            sy = screen.height / 2 - 100;
            ex = screen.width / 2 + 100;
            ey = screen.height / 2 + 100;
        }
    }

    Component.onDestruction: {
        if (Omarchy.active && loader.freeze)
            CUtils.deleteFile(frozenFile);
    }

    onPressed: event => {
        checkClientRects(event.x, event.y);
        ssx = event.x;
        ssy = event.y;
    }

    onReleased: {
        if (loader.closing || loader.capturing || (loader.freeze && !frozenReady))
            return;

        loader.capturing = true;
        if (loader.freeze)
            save();
        else
            captureDelay.start();
    }

    onPositionChanged: event => {
        if (loader.capturing || loader.closing)
            return;
        const x = event.x;
        const y = event.y;

        if (pressed) {
            onClient = false;
            sx = ssx;
            sy = ssy;
            ex = x;
            ey = y;
        } else {
            checkClientRects(x, y);
        }
    }

    focus: true
    Keys.onEscapePressed: {
        if (!loader.closing && !loader.capturing)
            closeAnim.start();
    }

    FrameAnimation {
        id: captureDelay

        // Give the compositor a frame with the selection decoration hidden.
        onTriggered: {
            if (currentFrame >= 2) {
                stop();
                if (Omarchy.active)
                    root.save();
                else
                    root.captureLiveFrame = true;
            }
        }
    }

    Timer {
        interval: 3000
        running: !root.loader.closing && (root.captureLiveFrame || root.loader.freeze) && !root.frozenReady
        onTriggered: root.captureFailed()
    }

    SequentialAnimation {
        id: closeAnim

        PropertyAction {
            target: root.loader
            property: "closing"
            value: true
        }
        ParallelAnimation {
            Anim {
                target: root
                property: "opacity"
                to: 0
                type: Anim.StandardLarge
            }
            Anim {
                target: root
                properties: "rsx,rsy"
                to: 0
            }
            Anim {
                target: root
                property: "sw"
                to: root.screen.width
            }
            Anim {
                target: root
                property: "sh"
                to: root.screen.height
            }
        }
        ScriptAction {
            script: root.deliver()
        }
        PropertyAction {
            target: root.loader
            property: "activeAsync"
            value: false
        }
    }

    Process {
        running: true
        command: ["hyprctl", "cursorpos", "-j"]
        stdout: StdioCollector {
            onStreamFinished: {
                if (text.trim().startsWith("{") && !root.loader.capturing) {
                    const pos = JSON.parse(text);
                    root.checkClientRects(pos.x - root.screen.x, pos.y - root.screen.y);
                }
            }
        }
    }

    Loader {
        id: screencopy

        asynchronous: true
        anchors.fill: parent

        active: !Omarchy.active && (root.loader.freeze || root.captureLiveFrame)
        visible: root.loader.freeze

        sourceComponent: ScreencopyView {
            captureSource: root.screen
            live: false

            onHasContentChanged: {
                if (hasContent && root.captureLiveFrame && !root.loader.closing && !root.saving)
                    root.save();
            }
        }
    }

    Process {
        id: capture

        onExited: code => {
            if (root.loader.closing)
                return;
            if (code !== 0) {
                root.captureFailed();
            } else if (root.loader.freeze) {
                frozenImage.source = root.frozenFile;
            } else {
                root.capturedPath = CUtils.toLocalFile(root.croppedFile);
                closeAnim.start();
            }
        }
    }

    Image {
        id: frozenImage

        anchors.fill: parent
        asynchronous: true
        cache: false
        visible: status === Image.Ready
        onStatusChanged: {
            if (status === Image.Error && !root.loader.closing)
                root.captureFailed();
        }
    }

    StyledRect {
        id: overlay

        anchors.fill: parent
        visible: root.selectionVisible
        color: Colours.palette.m3secondaryContainer
        opacity: 0.3

        layer.enabled: true
        layer.effect: Mask {
            maskSource: selectionWrapper
            maskInverted: true
        }
    }

    Item {
        id: selectionWrapper

        anchors.fill: parent
        layer.enabled: true
        visible: false

        Rectangle {
            id: selectionRect

            radius: root.realRounding
            x: root.rsx
            y: root.rsy
            implicitWidth: root.sw
            implicitHeight: root.sh
        }
    }

    Rectangle {
        id: border

        visible: root.selectionVisible
        color: "transparent"
        radius: root.realRounding > 0 ? root.realRounding + root.realBorderWidth : 0
        border.width: root.realBorderWidth
        border.color: Colours.palette.m3primary

        x: selectionRect.x - root.realBorderWidth
        y: selectionRect.y - root.realBorderWidth
        implicitWidth: selectionRect.implicitWidth + root.realBorderWidth * 2
        implicitHeight: selectionRect.implicitHeight + root.realBorderWidth * 2

        Behavior on border.color {
            CAnim {}
        }
    }

    Behavior on opacity {
        Anim {
            type: Anim.StandardLarge
        }
    }

    Behavior on rsx {
        enabled: !root.pressed

        Anim {}
    }

    Behavior on rsy {
        enabled: !root.pressed

        Anim {}
    }

    Behavior on sw {
        enabled: !root.pressed

        Anim {}
    }

    Behavior on sh {
        enabled: !root.pressed

        Anim {}
    }
}
