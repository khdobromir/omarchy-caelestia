pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import qs.Commons as Commons
import "native" as Native
import "native/ClipboardHistory.js" as History

Native.Clipboard {
    id: root

    property int snapshotSerial
    property list<string> snapshotKeys

    function imagePath(entry): string {
        const path = entry.path ?? "";
        const prefix = `${imageDir}/`;
        return path.startsWith(prefix) && /^[a-f0-9]{64}\.[a-zA-Z0-9]+$/.test(path.slice(prefix.length)) ? path : "";
    }

    function caelestiaQuery(queryJson: string): string {
        let query;
        try {
            query = JSON.parse(queryJson);
        } catch (_) {
            return "{}";
        }
        if (typeof query !== "string")
            return "{}";
        const rows = History.displayRows(history, query.slice(0, 256), 50, Commons.I18n.t, Commons.I18n.tn, Commons.I18n.formatNumber);
        snapshotSerial++;
        snapshotKeys = rows.map(row => entryKey(history[row.index]));
        return JSON.stringify({
            serial: snapshotSerial,
            count: history.length,
            rows: rows.map(row => ({text: row.previewText.slice(0, 300), image: row.entryType === "image" ? imagePath(history[row.index]) : ""}))
        });
    }

    function caelestiaAction(requestJson: string): string {
        let request;
        try {
            request = JSON.parse(requestJson);
        } catch (_) {
            return "unavailable";
        }
        if (!request || request.serial !== snapshotSerial)
            return "stale";
        if (request.action === "release") {
            snapshotKeys = [];
            return "ok";
        }
        if (!historyLoaded)
            return "stale";
        if (request.action === "clear") {
            confirmClearHistory();
            snapshotKeys = [];
            return "ok";
        }

        const key = Number.isInteger(request.row) && request.row >= 0 ? snapshotKeys[request.row] : "";
        const index = key ? history.findIndex(entry => entryKey(entry) === key) : -1;
        if (index < 0)
            return "stale";
        const entry = history[index];
        if (request.action === "copy") {
            if (entry.type === "image") {
                const path = imagePath(entry);
                if (!path)
                    return "unavailable";
                Quickshell.execDetached(["omarchy-clipboard-paste-file", "--copy-only", entry.mime, path]);
            } else {
                if (copyText.running)
                    return "busy";
                copyText.payload = entry.text;
                copyText.stdinEnabled = true;
                copyText.running = true;
            }
            return "ok";
        }
        if (request.action === "delete") {
            const previous = history;
            history = History.removeEntryAt(previous, index);
            pruneRemovedImages(previous, history);
            saveHistory();
            if (opened)
                rebuildDisplay(true);
            return "ok";
        }
        return "unavailable";
    }

    Process {
        id: copyText

        property string payload

        command: ["wl-copy", "--type", "text/plain;charset=utf-8"]
        onStarted: {
            write(payload);
            stdinEnabled = false;
            payload = "";
        }
    }
}
