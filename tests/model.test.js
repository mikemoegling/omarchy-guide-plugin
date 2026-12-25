// Run with: node --test tests/
const { test } = require("node:test")
const assert = require("node:assert")
const fs = require("node:fs")
const path = require("node:path")

const root = path.join(__dirname, "..")
const source = fs.readFileSync(path.join(root, "Model.js"), "utf8").replace(".pragma library", "")
const names = [...source.matchAll(/^function (\w+)/gm)].map(m => m[1])
const M = new Function(source + "\nreturn {" + names.join(",") + "}")()
const catalog = JSON.parse(fs.readFileSync(path.join(root, "data/catalog.json"), "utf8"))
const strings = JSON.parse(fs.readFileSync(path.join(root, "i18n/en.json"), "utf8"))
const system = over => ({ present: {}, desktop: {}, hidden: {}, bindings: {}, ...over })
const find = (rows, id) => rows.find(r => r.id === id)

test("release notes follow the installed version", () => {
  const url = "https://github.com/omacom/omarchy/releases"
  assert.equal(M.releaseNotesUrl("4.6.3-1"), url + "/tag/v4.6.3")
  assert.equal(M.releaseNotesUrl("4.7.0rc2-1"), url + "/tag/v4.7.0-rc2")
  for (const odd of ["", "dev (abc123)", "4.7.0.r12.gabc-1", "4.6.3/../../x", null]) assert.equal(M.releaseNotesUrl(odd), url)
})

test("saved state survives damage", () => {
  assert.deepEqual(M.parseState("not json"), { favorites: [], seenVersion: "", view: "cards" })
  assert.deepEqual(M.parseState('{"favorites":["a","a",5,""],"seenVersion":"<b>"}'), { favorites: ["a"], seenVersion: "", view: "cards" })
  assert.equal(M.parseState('{"view":"list"}').view, "list")
  assert.equal(M.parseState('{"view":"<b>"}').view, "cards")
  assert.deepEqual(M.toggled(["a", "b"], "a"), ["b"])
  assert.deepEqual(M.toggled(["b"], "a"), ["b", "a"])
})

test("shortcuts are the user's own", () => {
  const b = M.parseBindings([
    'SUPER SHIFT + F   → File manager\texec\tomarchy-launch-files',
    'SUPER + Z / XF86Calculator → Calculator\texec\tomacalc',
    'SUPER + E → Emojis\tlua\thl.dsp.global("omarchy:panel.omarchy.emojis")',
    "SUPER + W → WhatsApp\texec\tomarchy-launch-or-focus-webapp 'WhatsApp' 'https://web.whatsapp.com/'",
    "SUPER + C → Universal copy\t\t", "rubbish"].join("\n"))
  assert.deepEqual(b["omarchy-launch-files"], ["Super + Shift + F"])
  assert.deepEqual(b["omacalc"], ["Super + Z", "Calculator key"])
  assert.deepEqual(b["panel.omarchy.emojis"], ["Super + E"])
  const rows = M.buildEntries(catalog, system({ bindings: b }))
  assert.ok(find(rows, "web-whatsapp").available)
  assert.ok(!find(rows, "web-youtube").available)
  assert.deepEqual(find(M.buildEntries(catalog, system()), "folio").shortcuts, [])
})

test("only what is installed can be opened, and other apps are listed", () => {
  const app = name => ({ name, comment: "", icon: "" })
  const rows = M.buildEntries(catalog, system({
    present: { "cmd:fzf": true, "cmd:omarchy-launch-signal": true },
    desktop: { folio: app("Files"), "dev.zed.Zed": app("Zed"), "foot-server": app("Foot Server") }, hidden: { "foot-server": true } }))
  assert.ok(find(rows, "folio").available)
  assert.ok(!find(rows, "omacut").available)
  assert.ok(find(rows, "fzf").available)
  assert.ok(find(rows, "signal").installs)
  assert.equal(find(rows, "app:dev.zed.Zed").category, "yours")
  assert.equal(find(rows, "app:foot-server"), undefined)
  assert.ok(M.visibleRows(rows, "all", "", []).every(r => r.row.available))
  assert.equal(M.visibleRows(rows, "all", "", ["folio"])[0].section, "favorites")
  assert.equal(M.visibleRows(rows, "media", "zed", [])[0].row.name, "Zed")
  assert.equal(M.visibleRows(rows, "all", "omacut", [])[0].row.id, "omacut")
})

test("new entries stand out only in their own release", () => {
  assert.ok(M.isNew("4.6", "4.6.3-1"))
  for (const other of ["4.7.0-1", "4.60.0", "", "dev"]) assert.ok(!M.isNew("4.6", other), other)
  assert.ok(!M.isNew(undefined, ""))
  const desktop = { folio: { name: "Files", comment: "", icon: "" }, omacut: { name: "Omacut", comment: "", icon: "" } }
  const rows = version => M.buildEntries(catalog, system({ desktop, version }))
  const all = M.visibleRows(rows("4.6.3"), "all", "", ["folio"])
  assert.deepEqual(all.filter(r => r.row.id === "folio").map(r => r.section), ["favorites", "new"])
  assert.ok(M.visibleRows(rows("4.6.3"), "originals", "", []).some(r => r.row.id === "folio"))
  assert.equal(M.countIn(rows("4.7.0"), "new", []), 0)
  assert.equal(M.visibleRows(rows("4.7.0"), "all", "", []).find(r => r.row.id === "folio").section, "originals")
})

test("window tips use the user's own keys", () => {
  const tips = M.tipsFor(catalog.tips, M.parseBindings([
    "SUPER + W / SUPER + Q → Close window\tlua\thl.dsp.window.close()",
    'SUPER + COMMA → Act\tlua\thl.dsp.global("omarchy:ipc.notifications.act")'].join("\n")))
  assert.deepEqual(tips, [{ label: "Act on the last notification", keys: ["Super + ,"] }, { label: "Close window", keys: ["Super + W"] }])
  assert.deepEqual(M.tipsFor(undefined, {}), [])
})

test("cards wrap by section and the arrow keys follow the columns", () => {
  const rows = ["a", "a", "a", "a", "b", "b"].map((section, i) => ({ row: { id: i }, section }))
  const lines = M.cardLines(rows, 3, "")
  assert.deepEqual(lines.map(l => [l.heading, l.count, l.cells.map(c => c.index)]),
    [["a", 4, [0, 1, 2]], ["", 0, [3]], ["b", 2, [4, 5]]])
  assert.equal(M.cardBeside(lines, 2, 1), 3)
  assert.equal(M.cardBeside(lines, 3, 1), 4)
  assert.equal(M.cardBeside(lines, 5, -1), 3)
  assert.equal(M.cardBeside(lines, 1, -1), 1)
  assert.equal(M.cardBeside(lines, 5, 1), 5)
  assert.equal(M.cardBeside([], 0, 1), 0)
  assert.equal(M.cardLines([{ row: {}, section: "" }], 3, "web")[0].heading, "web")
  assert.equal(M.cardLines([{ row: {}, section: "" }], 3, "")[0].heading, "")
  assert.deepEqual(M.cardLines([], 3, "web"), [])
})

test("the catalog is sound and holds nothing personal", () => {
  const ids = catalog.entries.map(e => e.id), categories = catalog.categories.map(c => c.id)
  assert.equal(new Set(ids).size, ids.length)
  for (const e of catalog.entries) {
    assert.ok(categories.includes(e.category) && e.name && e.description, e.id)
    assert.ok(e.id === "snapshots" || M.launchFor(e, !!e.desktop), e.id)
  }
  for (const c of categories) assert.ok(strings["category." + c] && strings["intro." + c], c)
  const text = JSON.stringify(catalog)
  assert.doesNotMatch(text, /\/home\/|SUPER \+|@[\w.]+\.\w+/)
})
