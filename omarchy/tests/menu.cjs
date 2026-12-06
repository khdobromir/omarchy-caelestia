const assert = require("node:assert/strict");
const fs = require("node:fs");
const vm = require("node:vm");
const path = require("node:path");
const model = vm.createContext({});
// Qt's JavaScript engine does not expose Array.prototype.flat.
vm.runInContext("delete Array.prototype.flat", model);
vm.runInContext(fs.readFileSync(path.resolve(__dirname, "../../modules/launcher/services/OmarchyMenuModel.js"), "utf8"), model);
const defaults = model.readMenu(`{
// Native menu entries
"setup":{"label":"Setup"},
"setup.display":{"label":"Display"},
"setup.display.scale":{"label":"Scaling","action":"omarchy-setup-display"},
"setup.display.experimental":{"label":"Experimental","when":"guard","action":"do-not-run"},
"setup.locked":{"label":"Locked","disabled":"is-locked"},
"setup.locked.shell":{"label":"Shell","action":"never-bypass-parent"},
    "setup.dynamic":{"label":"Plugins","provider":"plugins","aliases":["addons","extensions"],"searchTerms":"modules"},
"orphan.child":{"label":"Orphan","action":"do-not-run"},
"custom.override":{"parent":"setup","label":"Original","action":"original",},
}`);
assert.equal(defaults["setup.display.scale"].label, "Scaling");
const custom = model.readMenu(`{"items":{"custom.override":{"parent":"setup","label":"Custom","action":"custom-action"}}}`);
const rows = new Map(Array.from(model.buildRows(defaults, custom, {"setup":{"label":"Настройки"}}), r => [r.id, r]));
assert.equal(rows.get("setup").name, "Настройки");
assert.equal(rows.get("setup.display.scale").route, "setup.display.scale");
assert.equal(rows.get("setup.display.experimental").route, "setup.display");
assert.equal(rows.get("setup.locked.shell").route, "setup");
assert.equal(rows.get("setup.dynamic").route, "setup.dynamic");
assert.match(rows.get("setup.dynamic").searchText, /addons extensions modules/);
assert.equal(rows.get("custom.override").name, "Custom");
assert.equal(rows.has("orphan.child"), false);
assert.equal(model.readMenu("{"), null);
assert.equal(model.readMenu('{"root":{"label":"comma,] retained"}}').root.label, "comma,] retained");

const protectedRows = new Map(Array.from(model.buildRows(model.readMenu(`{
  "system":{"label":"System"},
  "system.reboot":{"label":"Reboot","ctrl":"system.tiny","action":"test-reboot"},
  "system.tiny":{"label":"Reboot into Tiny","action":"test-tiny"},
  "setup":{"label":"Setup"},
  "setup.link":{"label":"Shortcut","target":"setup.restricted"},
  "setup.restricted":{"label":"Restricted","when":"false","provider":"fonts"},
  "setup.restricted.child":{"label":"Restricted child","action":"test-guarded"},
  "setup.disabled":{"label":"Disabled leaf","disabled":"true","action":"test-disabled"}
}`), {}, {}), row => [row.id, row]));
assert.equal(protectedRows.get("system.tiny").route, "system", "modifier alternatives must open their native parent");
assert.equal(protectedRows.get("system.reboot").route, "system", "session actions must open the native system menu");
assert.equal(protectedRows.get("setup.link").route, "setup", "links must pass through native selection");
assert.equal(protectedRows.get("setup.disabled").route, "setup");
assert.equal(protectedRows.get("setup.restricted.child").route, "setup");

const invalidOverride = model.buildRows(defaults, {"setup.locked": null}, {});
assert.equal(invalidOverride.find(row => row.id === "setup.locked.shell").route, "setup");
console.log("Omarchy source, translation, overrides and native guard routing verified");
