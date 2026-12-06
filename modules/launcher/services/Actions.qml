pragma Singleton

import ".."
import QtQuick
import Quickshell
import Caelestia.Config
import Caelestia.I18n
import Caelestia.Services
import qs.services
import qs.utils
import qs.modules.nexus

Searcher {
    id: root

    function transformSearch(search: string): string {
        return search.slice(GlobalConfig.launcher.actionPrefix.length);
    }

    list: variants.instances
    useFuzzy: GlobalConfig.launcher.useFuzzy.actions

    Variants {
        id: variants

        model: {
            const enableDangerous = GlobalConfig.launcher.enableDangerousActions;
            const actions = GlobalConfig.launcher.actions.values.filter(a => a.enabled && (enableDangerous || !a.dangerous));
            if (Omarchy.active) {
                actions.push({name: "Clipboard history", description: "Search saved clipboard entries", icon: "content_paste", command: ["omarchyClipboard"]});
                actions.push({name: "Omarchy", description: "Search system functions", icon: "settings", command: ["autocomplete", "omarchy"]});
                return actions.filter(a => a.command?.[0] !== "setMode" && !(a.command?.[0] === "autocomplete" && a.command[1] === "variant"));
            }
            return actions;
        }

        Action {}
    }

    component Action: QtObject {
        required property var modelData
        readonly property string name: modelData.name ? Tr.trMarked(modelData.name) : Tr.trCtx("Unnamed", "launcher action with no name")
        readonly property string desc: modelData.description ? Tr.trMarked(modelData.description) : Tr.trCtx("No description", "launcher action with no description")
        readonly property string icon: modelData.icon ?? "help_outline"
        readonly property list<string> command: modelData.command ?? []
        readonly property bool enabled: modelData.enabled ?? true
        readonly property bool dangerous: modelData.dangerous ?? false

        function onClicked(list: AppList): void {
            if (command.length === 0)
                return;

            if (command[0] === "autocomplete" && command.length > 1) {
                list.search.text = `${GlobalConfig.launcher.actionPrefix}${command[1]} `;
            } else if (command[0] === "setMode" && command.length > 1) {
                list.screenState.launcher = false;
                Colours.setMode(command[1]);
            } else {
                list.screenState.launcher = false;
                if (Omarchy.active && command[0] === "omarchyClipboard") {
                    Omarchy.clipboardRequested();
                    return;
                }
                if (Omarchy.active && command.join(" ") === "caelestia wallpaper -r") {
                    Wallpapers.setRandom();
                    return;
                }
                if (Omarchy.active && command.join(" ") === "caelestia shell nexus open") {
                    WindowFactory.create();
                    return;
                }
                if (!SessionManager.exec(command))
                    Quickshell.execDetached(command);
            }
        }
    }
}
