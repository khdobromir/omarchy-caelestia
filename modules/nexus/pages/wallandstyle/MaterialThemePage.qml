pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Caelestia.Components
import Caelestia.Config
import Caelestia.I18n
import Caelestia.Models
import qs.components
import qs.components.controls
import qs.components.filedialog
import qs.services
import qs.utils
import qs.modules.launcher.services
import qs.modules.nexus.common

PageBase {
    id: root

    property string imagePath
    property string mode: MaterialThemes.settings?.mode ?? (Colours.light ? "light" : "dark")
    property string variant: MaterialThemes.settings?.variant ?? "tonalspot"
    property var preview
    property string message
    property bool failed

    function run(action: string, extra: var): void {
        message = "";
        failed = false;
        const args = action === "auto-disable" ? [] : ["--mode", mode, "--variant", variant];
        if (!action.startsWith("auto-"))
            args.unshift(imagePath);
        MaterialThemes.run(action, args.concat(extra ?? []));
    }

    title: Tr.tr("Dynamic Material 3")
    isSubPage: true

    onImagePathChanged: preview = null
    onModeChanged: preview = null
    onVariantChanged: preview = null

    Component.onCompleted: MaterialThemes.check()

    ColumnLayout {
        anchors.horizontalCenter: parent.horizontalCenter
        width: root.cappedWidth
        spacing: Tokens.spacing.medium

        StyledText {
            Layout.fillWidth: true
            visible: !MaterialThemes.available
            text: MaterialThemes.checking ? Tr.tr("Checking Material 3 support") : Tr.tr("Material 3 generation requires materialyoucolor.")
            color: Colours.palette.m3onSurfaceVariant
            font: Tokens.font.body.medium
            wrapMode: Text.WordWrap
        }

        RowLayout {
            visible: MaterialThemes.available
            enabled: !MaterialThemes.busy
            spacing: Tokens.spacing.large

            StyledRadioButton {
                text: Tr.tr("Light theme")
                checked: root.mode === "light"
                onClicked: root.mode = "light"
            }

            StyledRadioButton {
                text: Tr.tr("Dark theme")
                checked: root.mode === "dark"
                onClicked: root.mode = "dark"
            }
        }

        GridLayout {
            columns: 3
            visible: MaterialThemes.available
            enabled: !MaterialThemes.busy
            columnSpacing: Tokens.spacing.large
            rowSpacing: Tokens.spacing.medium

            Repeater {
                model: M3Variants.list

                StyledRadioButton {
                    required property var modelData

                    text: modelData.name
                    checked: root.variant === modelData.variant
                    onClicked: root.variant = modelData.variant
                }
            }
        }

        ButtonRow {
            Layout.topMargin: Tokens.spacing.medium
            visible: MaterialThemes.available || MaterialThemes.automatic
            spacing: Tokens.spacing.small

            IconTextButton {
                icon: MaterialThemes.automatic ? "undo" : "wallpaper"
                text: MaterialThemes.automatic ? Tr.tr("Restore previous theme") : Tr.tr("Follow wallpaper")
                type: IconTextButton.Tonal
                disabled: MaterialThemes.busy
                onClicked: root.run(MaterialThemes.automatic ? "auto-disable" : "auto-enable")
            }

            IconTextButton {
                visible: MaterialThemes.automatic && MaterialThemes.available &&
                    (root.mode !== MaterialThemes.settings?.mode || root.variant !== MaterialThemes.settings?.variant)
                icon: "palette"
                text: Tr.tr("Update wallpaper palette")
                type: IconTextButton.Tonal
                disabled: MaterialThemes.busy
                onClicked: root.run("auto-enable")
            }
        }

        ButtonRow {
            visible: MaterialThemes.available
            spacing: Tokens.spacing.small

            IconTextButton {
                icon: "photo_library"
                text: Tr.tr("Choose image")
                type: IconTextButton.Tonal
                disabled: MaterialThemes.busy
                onClicked: imageDialog.open()

                FileDialog {
                    id: imageDialog

                    title: Tr.tr("Select an image")
                    filterLabel: Tr.tr("Image files")
                    filters: Images.validImageExtensions
                    onAccepted: path => root.imagePath = path
                }
            }

            IconTextButton {
                icon: "visibility"
                text: Tr.tr("Preview")
                type: IconTextButton.Tonal
                disabled: !root.imagePath || MaterialThemes.busy
                onClicked: root.run("preview")
            }
        }

        StyledText {
            Layout.fillWidth: true
            visible: root.imagePath
            text: Paths.shortenHome(root.imagePath)
            textFormat: Text.PlainText
            font: Tokens.font.label.small
            color: Colours.palette.m3onSurfaceVariant
            elide: Text.ElideMiddle
        }

        RowLayout {
            visible: !!root.preview
            Layout.fillWidth: true
            spacing: Tokens.spacing.small

            Repeater {
                model: ["surface", "primary", "secondary", "tertiary", "error"]

                StyledRect {
                    required property string modelData

                    Layout.fillWidth: true
                    implicitHeight: Tokens.padding.extraLarge * 2
                    color: root.preview ? `#${root.preview.colours[modelData]}` : "transparent"
                    radius: Tokens.rounding.medium
                    border.width: 1
                    border.color: Colours.palette.m3outlineVariant
                }
            }
        }

        ToggleRow {
            id: setWallpaper

            visible: !!root.preview
            text: Tr.tr("Use image as wallpaper when applying")
            first: true
            last: true
            disabled: MaterialThemes.busy
        }

        StyledTextField {
            id: name

            visible: !!root.preview
            Layout.fillWidth: true
            placeholderText: Tr.tr("Theme name")
        }

        ButtonRow {
            visible: !!root.preview
            spacing: Tokens.spacing.small

            IconTextButton {
                icon: "save"
                text: Tr.tr("Save theme")
                type: IconTextButton.Tonal
                disabled: !name.text.trim() || MaterialThemes.busy
                onClicked: root.run("save", ["--name", name.text])
            }

            IconTextButton {
                icon: "check"
                text: Tr.tr("Apply")
                type: IconTextButton.Filled
                disabled: MaterialThemes.busy
                onClicked: root.run("apply", setWallpaper.checked ? ["--wallpaper"] : [])
            }
        }

        StyledText {
            Layout.fillWidth: true
            visible: MaterialThemes.busy || root.message
            text: MaterialThemes.busy ? Tr.tr("Generating palette…") : root.message
            textFormat: Text.PlainText
            font: Tokens.font.body.medium
            color: root.failed ? Colours.palette.m3error : Colours.palette.m3onSurfaceVariant
            wrapMode: Text.WordWrap
        }

        Connections {
            function onCompleted(action: string, result: string): void {
                if (action === "preview") {
                    root.preview = JSON.parse(result);
                } else if (action === "save") {
                    Schemes.reload();
                    root.message = Tr.tr("Saved %1").arg(result);
                } else if (action === "apply") {
                    Schemes.reload();
                    root.message = Tr.tr("Applied %1").arg(result);
                }
            }

            function onFailed(message: string): void {
                root.failed = true;
                root.message = message;
            }

            target: MaterialThemes
        }
    }
}
