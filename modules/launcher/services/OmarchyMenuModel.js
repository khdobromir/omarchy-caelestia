function readMenu(text) {
    const raw = text.replace(/"(?:\\.|[^"\\])*"|\/\/[^\n]*|\/\*[\s\S]*?\*\//g,
        token => token.startsWith('"') ? token : "").replace(/"(?:\\.|[^"\\])*"|,(?=\s*[}\]])/g,
        token => token === "," ? "" : token);
    try {
        const catalog = JSON.parse(raw.trim() || "{}");
        const items = catalog?.items ?? catalog;
        return isObject(items) ? items : null;
    } catch (_) {
        return null;
    }
}

function isObject(value) {
    return !!value && typeof value === "object" && !Array.isArray(value);
}

function buildRows(defaults, extensions, catalog) {
    const items = Object.create(null);
    const overrides = new Set();
    for (const [id, entry] of Object.entries(defaults)) {
        if (isObject(entry))
            items[id] = entry;
    }
    for (const [id, entry] of Object.entries(extensions)) {
        if (isObject(entry)) {
            items[id] = entry;
            overrides.add(id);
        }
    }

    const labels = Object.create(null);
    const modifierActions = new Set();
    for (const [id, entry] of Object.entries(items)) {
        labels[id] = String((overrides.has(id) ? entry.label : catalog[id]?.label || entry.label) || id);
        modifierActions.add(entry.alt);
        modifierActions.add(entry.ctrl);
    }

    const rows = [];
    for (const [id, entry] of Object.entries(items)) {
        if (id === "root")
            continue;

        const path = [];
        const seen = new Set([id]);
        let parent = parentId(id, entry);
        while (parent !== "root" && !seen.has(parent) && labels[parent]) {
            path.unshift(parent);
            seen.add(parent);
            parent = parentId(parent, items[parent]);
        }
        if (parent !== "root")
            continue;

        // Native route activation skips guards, link selection and modifier handling.
        // Hand session operations and restricted rows off to their nearest native menu.
        const root = items.root;
        if (root?.action || root?.target || root?.when || root?.disabled)
            continue;
        let route = "root";
        for (const target of [...path, id]) {
            const item = items[target];
            if (!/^[a-z0-9][a-z0-9.-]*$/.test(target) || target === "menu" || target === "go" || item.when || item.disabled || item.target)
                break;
            if (item.action && (target !== id || modifierActions.has(id) || id.startsWith("system.") && id !== "system.about"))
                break;
            route = target;
        }

        const nativeText = overrides.has(id) ? entry : catalog[id] ?? {};
        const parents = path.map(key => labels[key]);
        const description = String(nativeText.description || entry.description || "");
        const name = labels[id];
        rows.push({
            id, name, route,
            order: rows.length,
            category: path.length === 0,
            direct: route === id,
            description: [parents.join(" › "), description].filter(Boolean).join(" · "),
            searchText: [name, id, ...parents, entry.label, description].concat(entry.aliases, entry.searchTerms).filter(Boolean).join(" "),
            icon: entry.action && route === id ? "terminal" : "settings"
        });
    }
    return rows;
}

function parentId(id, entry) {
    return entry.parent ?? (id.includes(".") ? id.slice(0, id.lastIndexOf(".")) : "root");
}
