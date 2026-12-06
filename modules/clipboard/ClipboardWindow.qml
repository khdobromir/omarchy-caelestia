pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Caelestia.Config
import Caelestia.I18n
import qs.components
import qs.components.containers
import qs.components.controls
import qs.services
import qs.utils

StyledWindow {
    id: root

    signal dismissed

    property var snapshot: ({serial: 0, count: 0, rows: []})
    property bool confirming
    property string failure
    readonly property list<string> backend: ["omarchy-shell", "shell", "call", "omarchy.clipboard"]

    function action(name: string, row: int): void {
        if (!snapshot.serial || change.running || query.running || (name !== "clear" && row < 0))
            return;
        change.actionName = name;
        change.exec([...backend, "caelestiaAction", JSON.stringify({serial: snapshot.serial, action: name, row})]);
    }

    name: "clipboard"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.exclusionMode: ExclusionMode.Ignore
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive
    anchors.top: true
    anchors.bottom: true
    anchors.left: true
    anchors.right: true

    Component.onDestruction: {
        if (snapshot.serial)
            Quickshell.execDetached([...backend, "caelestiaAction", JSON.stringify({serial: snapshot.serial, action: "release"})]);
    }

    FileView {
        path: `${Paths.home}/.local/state/omarchy/clipboard-history.json`
        watchChanges: true
        preload: false
        printErrors: false
        onFileChanged: refresh.restart()
    }

    Timer {
        id: refresh

        interval: 120
        onTriggered: {
            if (query.running || change.running)
                restart();
            else
                query.exec([...root.backend, "caelestiaQuery", JSON.stringify(search.text)]);
        }
    }

    Process {
        id: query

        stdout: StdioCollector { id: reply }
        onExited: code => {
            try {
                const next = code === 0 ? JSON.parse(reply.text) : null;
                if (next && Number.isInteger(next.serial) && Array.isArray(next.rows)) {
                    root.snapshot = next;
                    return;
                }
            } catch (_) {
                // Fall back to the native picker when the extension is unavailable.
            }
            Quickshell.execDetached(["omarchy-shell", "shell", "toggle", "omarchy.clipboard", "{}"]);
            root.dismissed();
        }
    }

    Process {
        id: change

        property string actionName

        stdout: StdioCollector { id: result }
        onExited: code => {
            const ok = code === 0 && result.text.trim() === "ok";
            if (ok && actionName === "copy") {
                root.dismissed();
                return;
            }
            root.failure = ok ? "" : Tr.tr("Clipboard history changed. Select the entry again.");
            refresh.restart();
        }
    }

    MouseArea {
        anchors.fill: parent
        onClicked: root.dismissed()

        Rectangle {
            anchors.fill: parent
            color: Qt.alpha(Colours.palette.m3scrim, 0.35)
        }
    }

    StyledRect {
        id: card

        anchors.centerIn: parent
        width: Math.min(parent.width - 32, 640)
        height: Math.min(parent.height - 32, 480)
        color: Colours.tPalette.m3surfaceContainer
        radius: Tokens.rounding.extraLarge
        opacity: 0

        Component.onCompleted: opacity = 1
        Behavior on opacity { Anim { type: Anim.DefaultEffects } }

        MouseArea { anchors.fill: parent }

        ColumnLayout {
            anchors.fill: parent
            anchors.margins: Tokens.padding.large
            spacing: Tokens.spacing.medium

            SearchBar {
                id: search

                Layout.fillWidth: true
                placeholderText: Tr.tr("Search clipboard history")
                maximumLength: 256
                onTextChanged: refresh.restart()
                onAccepted: if (!root.confirming) root.action("copy", entries.currentIndex)

                Keys.onUpPressed: entries.decrementCurrentIndex()
                Keys.onDownPressed: entries.incrementCurrentIndex()
                Keys.onEscapePressed: {
                    if (root.confirming)
                        root.confirming = false;
                    else
                        root.dismissed();
                }
                Keys.onPressed: event => {
                    if (!root.confirming && event.key === Qt.Key_Delete && (event.modifiers & Qt.ControlModifier)) {
                        root.action("delete", entries.currentIndex);
                        event.accepted = true;
                    }
                }

                Component.onCompleted: {
                    forceActiveFocus();
                    refresh.restart();
                }
            }

            StyledListView {
                id: entries

                Layout.fillWidth: true
                Layout.fillHeight: true
                model: root.snapshot.rows
                onModelChanged: currentIndex = 0
                clip: true

                StyledScrollBar.vertical: StyledScrollBar { flickable: entries }

                StyledText {
                    anchors.centerIn: parent
                    visible: entries.count === 0
                    text: root.snapshot.serial === 0 ? Tr.tr("Loading clipboard history…") : Tr.tr("No entries found")
                    color: Colours.palette.m3onSurfaceVariant
                }

                delegate: StyledRect {
                    id: entry

                    required property var modelData
                    required property int index

                    width: entries.width - Tokens.padding.large
                    implicitHeight: 54
                    radius: Tokens.rounding.large
                    color: index === entries.currentIndex ? Colours.palette.m3secondaryContainer : "transparent"

                    StateLayer {
                        radius: entry.radius
                        disabled: root.confirming
                        onClicked: root.action("copy", entry.index)
                    }

                    RowLayout {
                        anchors.fill: parent
                        anchors.margins: Tokens.padding.small
                        spacing: Tokens.spacing.medium

                        Image {
                            visible: !!entry.modelData.image
                            Layout.preferredWidth: 42
                            Layout.preferredHeight: 42
                            source: entry.modelData.image ? Qt.resolvedUrl(entry.modelData.image) : ""
                            sourceSize: Qt.size(84, 84)
                            asynchronous: true
                            cache: false
                            fillMode: Image.PreserveAspectFit
                        }

                        StyledText {
                            Layout.fillWidth: true
                            text: entry.modelData.text
                            textFormat: Text.PlainText
                            elide: Text.ElideRight
                            color: entry.index === entries.currentIndex ? Colours.palette.m3onSecondaryContainer : Colours.palette.m3onSurface
                        }

                        IconButton {
                            icon: "delete"
                            type: IconButton.Text
                            Accessible.name: Tr.tr("Delete entry")
                            disabled: root.confirming
                            onClicked: root.action("delete", entry.index)
                        }
                    }
                }
            }

            StyledText {
                visible: !!root.failure
                text: root.failure
                color: Colours.palette.m3error
            }

            RowLayout {
                Layout.fillWidth: true

                StyledText {
                    Layout.fillWidth: true
                    visible: root.confirming
                    text: Tr.tr("Clear clipboard history?")
                }

                Item { Layout.fillWidth: !root.confirming }

                TextButton {
                    visible: root.confirming
                    text: Tr.trCtx("Cancel", "button")
                    type: TextButton.Text
                    onClicked: root.confirming = false
                }

                TextButton {
                    text: root.confirming ? Tr.trCtx("Clear", "button") : Tr.tr("Clear history")
                    disabled: root.snapshot.count === 0 || change.running || query.running
                    onClicked: {
                        if (root.confirming)
                            root.action("clear", -1);
                        root.confirming = !root.confirming;
                    }
                }
            }
        }
    }
}
