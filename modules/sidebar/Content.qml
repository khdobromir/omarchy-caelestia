import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Caelestia.Config
import Caelestia.I18n
import qs.components
import qs.services

Item {
    id: root

    required property Props props
    required property ScreenState screenState

    ColumnLayout {
        id: layout

        anchors.fill: parent
        spacing: Tokens.spacing.medium

        StyledRect {
            Layout.fillWidth: true
            Layout.fillHeight: true

            radius: Tokens.rounding.large
            color: Colours.tPalette.m3surfaceContainerLow

            Loader {
                anchors.fill: parent
                active: !Omarchy.active

                sourceComponent: NotifDock {
                    objectName: "sidebarNotifications"

                    props: root.props
                    screenState: root.screenState
                }
            }

            Button {
                anchors.centerIn: parent
                visible: Omarchy.active
                text: Tr.tr("Open notification history")
                onClicked: {
                    root.screenState.sidebar = false;
                    Omarchy.showNotificationHistory();
                }
            }
        }

        StyledRect {
            Layout.topMargin: Tokens.padding.large - layout.spacing
            Layout.fillWidth: true
            implicitHeight: 1

            color: Colours.tPalette.m3outlineVariant
        }
    }
}
