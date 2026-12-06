pragma Singleton
pragma ComponentBehavior: Bound

import ".."
import QtQuick
import Quickshell
import Quickshell.Io
import Caelestia
import Caelestia.Config
import Caelestia.I18n
import qs.services
import qs.utils

Searcher {
    id: root

    property string standaloneScheme
    property string currentVariant
    readonly property string currentScheme: Omarchy.active ? `${Colours.scheme} omarchy` : standaloneScheme
    readonly property bool loading: getSchemes.running
    readonly property bool applying: setTheme.running
    property string pendingTheme

    function transformSearch(search: string): string {
        return search.slice(`${GlobalConfig.launcher.actionPrefix}scheme `.length);
    }

    function selector(item: var): string {
        return Omarchy.active ? `${item.displayName} ${item.name}` : `${item.name} ${item.flavour}`;
    }

    function reload(): void {
        if (Omarchy.active)
            getSchemes.running = true;
        else
            getCurrent.running = true;
    }

    function apply(name: string, flavour: string): bool {
        if (!Omarchy.active) {
            Quickshell.execDetached(["caelestia", "scheme", "set", "-n", name, "-f", flavour]);
            return true;
        }
        if (setTheme.running)
            return false;
        if (name !== Colours.scheme) {
            pendingTheme = name;
            setTheme.running = true;
        }
        return true;
    }

    list: schemes.instances
    useFuzzy: GlobalConfig.launcher.useFuzzy.schemes
    keys: Omarchy.active ? ["displayName", "name"] : ["name", "flavour"]
    weights: [0.9, 0.1]

    Variants {
        id: schemes

        Scheme {}
    }

    Process {
        id: getSchemes

        running: !Omarchy.active
        command: Omarchy.active ? [`${Paths.libdir}/omarchy-theme-sync`, "--catalog"] : ["caelestia", "scheme", "list"]
        stdout: StdioCollector {
            onStreamFinished: {
                if (!text.trim())
                    return;
                const schemeData = JSON.parse(text);
                if (Omarchy.active) {
                    schemes.model = schemeData;
                    return;
                }
                const list = Object.entries(schemeData).map(([name, f]) => Object.entries(f).map(([flavour, colours]) => ({
                                name,
                                flavour,
                                colours
                            })));

                const flat = [];
                for (const s of list)
                    for (const f of s)
                        flat.push(f);

                schemes.model = flat.sort((a, b) => String(a.name + a.flavour).localeCompare((b.name + b.flavour)));
            }
        }
    }

    Process {
        id: getCurrent

        running: true
        command: Omarchy.active ? [] : ["caelestia", "scheme", "get", "-nfv"]
        stdout: StdioCollector {
            onStreamFinished: {
                const [name, flavour, variant] = text.trim().split("\n");
                root.standaloneScheme = `${name} ${flavour}`;
                root.currentVariant = variant;
            }
        }
    }

    Process {
        id: setTheme

        command: ["omarchy", "theme", "set", root.pendingTheme]
        onExited: exitCode => {
            if (exitCode !== 0) {
                Toaster.toast(Tr.tr("Theme could not be applied"), root.pendingTheme, "palette", Toast.Warning);
                console.warn(`Omarchy could not apply theme ${root.pendingTheme} (exit ${exitCode})`);
            }
        }
    }

    component Scheme: QtObject {
        required property var modelData
        readonly property string name: modelData.name
        readonly property string displayName: modelData.displayName ?? name
        readonly property string flavour: modelData.flavour
        readonly property string mode: modelData.mode ?? ""
        readonly property var colours: modelData.colours

        function onClicked(list: AppList): void {
            if (root.apply(name, flavour))
                list.screenState.launcher = false;
        }
    }
}
