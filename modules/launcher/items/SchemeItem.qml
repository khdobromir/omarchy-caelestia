import QtQuick
import Caelestia.Config
import Caelestia.I18n
import qs.components
import qs.services
import qs.modules.launcher.services

Item {
    id: root

    required property Schemes.Scheme modelData

    signal activated

    implicitHeight: Tokens.sizes.launcher.itemHeight

    anchors.left: parent?.left
    anchors.right: parent?.right

    StateLayer {
        radius: Tokens.rounding.large
        disabled: Schemes.applying
        onClicked: root.activated()
    }

    Item {
        anchors.fill: parent
        anchors.leftMargin: Tokens.padding.medium
        anchors.rightMargin: Tokens.padding.medium
        anchors.margins: Tokens.padding.small

        StyledRect {
            id: preview

            anchors.verticalCenter: parent.verticalCenter

            border.width: 1
            border.color: Qt.alpha(root.modelData?.colours ? `#${root.modelData.colours.outline}` : Colours.palette.m3outline, 0.5)

            color: root.modelData?.colours ? `#${root.modelData.colours.surface}` : Colours.palette.m3surfaceVariant
            radius: Tokens.rounding.full
            implicitWidth: parent.height * 0.8
            implicitHeight: parent.height * 0.8

            Item {
                anchors.top: parent.top
                anchors.bottom: parent.bottom
                anchors.right: parent.right

                implicitWidth: parent.implicitWidth / 2
                clip: true

                StyledRect {
                    anchors.top: parent.top
                    anchors.bottom: parent.bottom
                    anchors.right: parent.right

                    implicitWidth: preview.implicitWidth
                    color: root.modelData?.colours ? `#${root.modelData.colours.primary}` : Colours.palette.m3outlineVariant
                    radius: Tokens.rounding.full
                }
            }
        }

        Column {
            anchors.left: preview.right
            anchors.leftMargin: Tokens.spacing.medium
            anchors.verticalCenter: parent.verticalCenter

            width: parent.width - preview.width - anchors.leftMargin - (current.active ? current.width + Tokens.spacing.medium : 0)
            spacing: 0

            StyledText {
                text: Omarchy.active ? root.modelData?.displayName ?? "" : root.modelData?.flavour ?? ""
                textFormat: Omarchy.active ? Text.PlainText : Text.AutoText
                elide: Text.ElideRight
                width: parent.width
                font: Tokens.font.body.medium
            }

            StyledText {
                text: {
                    if (!Omarchy.active)
                        return root.modelData?.name ?? "";
                    switch (root.modelData?.mode) {
                    case "light": return Tr.tr("Light theme");
                    case "dark": return Tr.tr("Dark theme");
                    default: return Tr.tr("Preview unavailable");
                    }
                }
                font: Tokens.font.body.small
                color: Colours.palette.m3outline

                elide: Text.ElideRight
                anchors.left: parent.left
                anchors.right: parent.right
            }
        }

        Loader {
            id: current

            asynchronous: true
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter

            active: `${root.modelData?.name} ${root.modelData?.flavour}` === Schemes.currentScheme

            sourceComponent: MaterialIcon {
                text: "check"
                color: Colours.palette.m3onSurfaceVariant
                fontStyle: Tokens.font.icon.large
            }
        }
    }
}
