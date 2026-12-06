pragma Singleton
pragma ComponentBehavior: Bound

import ".."
import "OmarchyMenuModel.js" as Menu
import QtQuick
import Quickshell
import Quickshell.Io
import Caelestia.Config
import Caelestia.I18n
import qs.utils

Searcher {
    id: root

    property int refCount
    readonly property bool active: refCount > 0
    readonly property string omarchyPath: Quickshell.env("OMARCHY_PATH") || "/usr/share/omarchy"
    property string language: "en"

    function transformSearch(search: string): string {
        return search.slice(GlobalConfig.launcher.actionPrefix.length + "omarchy".length).trim();
    }

    function results(search: string): var {
        return transformSearch(search) ? query(search) : list.filter(row => row.category);
    }

    list: [...variants.instances].sort((a, b) => a.order - b.order)
    key: "searchText"
    useFuzzy: GlobalConfig.launcher.useFuzzy.actions

    MenuSource {
        id: defaults

        filename: `${root.omarchyPath}/default/omarchy/omarchy-menu.jsonc`
    }

    MenuSource {
        id: extensions

        filename: `${Paths.home}/.config/omarchy/extensions/omarchy-menu.jsonc`
    }

    MenuSource {
        id: catalog

        filename: `${root.omarchyPath}/default/i18n/${root.language}/menu.json`
    }

    FileView {
        path: root.active ? (Quickshell.env("OMARCHY_LANGUAGE_FILE") || `${Quickshell.env("XDG_CONFIG_HOME") || `${Paths.home}/.config`}/omarchy/language`) : ""
        watchChanges: root.active
        printErrors: false
        onLoaded: {
            const code = text().trim();
            root.language = /^[a-z]{2,3}(-[A-Za-z]{2})?$/.test(code) ? code : "en";
        }
        onLoadFailed: root.language = "en"
        onFileChanged: reload()
    }

    Variants {
        id: variants

        model: root.active ? Menu.buildRows(defaults.entries, extensions.entries, catalog.entries) : []

        QtObject {
            required property var modelData
            readonly property string name: modelData.name
            readonly property string searchText: modelData.searchText
            readonly property int order: modelData.order
            readonly property bool category: modelData.category
            readonly property bool plainText: true
            readonly property string desc: modelData.direct ? modelData.description : Tr.tr("Open in Omarchy · %1").arg(modelData.description || modelData.name)
            readonly property string icon: modelData.icon

            function onClicked(list: AppList): void {
                const route = modelData.route;
                list.screenState.launcher = false;
                Quickshell.execDetached(["omarchy-menu", "summon", route]);
            }
        }
    }

    component MenuSource: FileView {
        required property string filename
        property var entries: ({})

        path: root.active ? filename : ""
        watchChanges: root.active
        printErrors: false
        onLoaded: entries = Menu.readMenu(text()) ?? entries
        onLoadFailed: entries = ({})
        onFileChanged: reload()
    }
}
