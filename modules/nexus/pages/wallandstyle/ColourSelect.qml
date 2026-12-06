pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Caelestia.Config
import Caelestia.I18n
import qs.components
import qs.components.controls
import qs.services
import qs.modules.launcher.items
import qs.modules.launcher.services
import qs.modules.nexus.common

PageBase {
    id: root

    title: Tr.tr("Colours")
    isSubPage: true

    Loader {
        anchors.horizontalCenter: parent.horizontalCenter
        width: root.cappedWidth
        sourceComponent: Omarchy.active ? themePicker : placeholder

        Component {
            id: themePicker

            ColumnLayout {
                spacing: Tokens.spacing.small
                Component.onCompleted: Schemes.reload()

                SearchBar {
                    id: filter

                    Layout.fillWidth: true
                    placeholderText: Tr.tr("Search themes")
                    onAccepted: {
                        const first = themes.model[0];
                        if (first)
                            Schemes.apply(first.name, first.flavour);
                    }
                }

                IconTextButton {
                    Layout.alignment: Qt.AlignRight
                    icon: "auto_awesome"
                    text: Tr.tr("Dynamic Material 3")
                    type: IconTextButton.Tonal
                    onClicked: root.nState.openSubPage(4)
                }

                Column {
                    Layout.fillWidth: true
                    spacing: Tokens.spacing.small

                    Repeater {
                        id: themes

                        model: Schemes.query(`${GlobalConfig.launcher.actionPrefix}scheme ${filter.text}`)

                        SchemeItem {
                            onActivated: Schemes.apply(modelData.name, modelData.flavour)
                        }
                    }
                }

                StyledText {
                    Layout.alignment: Qt.AlignHCenter
                    visible: themes.count === 0
                    text: Schemes.loading ? Tr.tr("Loading themes") : Tr.tr("No results")
                    color: Colours.palette.m3outlineVariant
                    font: Tokens.font.body.large
                }
            }
        }

        Component {
            id: placeholder

            Item {
                implicitHeight: root.flickable.height - root.flickable.topMargin - root.flickable.bottomMargin

                ColumnLayout {
                    anchors.centerIn: parent
                    spacing: Tokens.padding.extraSmall

                    MaterialIcon {
                        Layout.alignment: Qt.AlignHCenter
                        text: "handyman"
                        color: Colours.palette.m3outlineVariant
                        fontStyle: Tokens.font.icon.extraLarge
                    }

                    StyledText {
                        Layout.alignment: Qt.AlignHCenter
                        text: Tr.tr("Page under construction")
                        color: Colours.palette.m3outlineVariant
                        font: Tokens.font.title.large
                    }

                    StyledText {
                        Layout.alignment: Qt.AlignHCenter
                        text: Tr.tr("This page will be available in a future update.")
                        color: Colours.palette.m3outlineVariant
                        font: Tokens.font.body.large
                    }
                }
            }
        }
    }
}
