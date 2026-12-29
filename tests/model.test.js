// Run with: node --test tests/
const { test } = require("node:test")
const assert = require("node:assert")
const fs = require("node:fs")
const path = require("node:path")
const os = require("node:os")
const { spawnSync } = require("node:child_process")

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

const run = argv => spawnSync(argv[0], argv.slice(1), { encoding: "utf8", maxBuffer: 1 << 26 })

test("probes are bounded and print everything or nothing", () => {
  assert.equal(run(M.probeCommand('printf "%s\\n" "$@"', ["a b", "$(id)"])).stdout, "a b\n$(id)\n")
  const limit = 256 * 1024
  assert.equal(run(M.probeCommand(`head -c ${limit} /dev/zero | tr "\\0" x`)).stdout.length, limit + 1)
  assert.equal(run(M.probeCommand(`head -c ${limit + 1} /dev/zero | tr "\\0" x`)).stdout, "")
  assert.equal(run(M.probeCommand("yes")).stdout, "")
  const stalled = M.probeCommand("echo partial; sleep 60 & sleep 60")
  assert.equal(stalled[3], "10")
  stalled[3] = "1"
  const started = Date.now()
  const result = run(stalled)
  assert.equal(result.status, 124)
  assert.equal(result.stdout, "")
  assert.ok(Date.now() - started < 5000)
})

test("one action keeps a sane number of shortcuts", () => {
  const chords = Array.from({ length: 1000 }, (_, i) => "SUPER + F" + i).join(" / ")
  assert.equal(M.parseBindings(chords + " → Busy\texec\tbusy")["busy"].length, 16)
})

test("setting up state never writes through a link or over a file", t => {
  const top = fs.mkdtempSync(path.join(os.tmpdir(), "guide-test-"))
  t.after(() => fs.rmSync(top, { recursive: true }))
  const dir = path.join(top, "state dir"), file = path.join(dir, "state.json"), outside = path.join(top, "outside")
  const setup = () => run(M.stateSetupCommand(dir)).status
  assert.equal(setup(), 0)
  assert.equal(fs.readFileSync(file, "utf8"), "{}\n")
  assert.deepEqual(fs.readdirSync(dir), ["state.json"])
  fs.writeFileSync(file, "mine")
  assert.equal(setup(), 0)
  assert.equal(fs.readFileSync(file, "utf8"), "mine")
  fs.rmSync(file)
  fs.symlinkSync(outside, file)
  assert.notEqual(setup(), 0)
  assert.ok(!fs.existsSync(outside))
  // The name is taken between the check and the write.
  for (const take of ['ln -s "$OUT" state.json', 'echo mine >state.json']) {
    fs.rmSync(file, { force: true })
    const argv = M.stateSetupCommand(dir)
    argv[2] = argv[2].replace("  echo", "  " + take.replace("$OUT", outside) + "\n  echo")
    run(argv)
    assert.ok(!fs.existsSync(outside))
    assert.deepEqual(fs.readdirSync(dir), ["state.json"])
  }
  assert.equal(fs.readFileSync(file, "utf8"), "mine\n")
  // A link to a file that exists, and a link in place of the directory.
  fs.writeFileSync(outside, "theirs")
  fs.rmSync(file)
  fs.symlinkSync(outside, file)
  assert.notEqual(setup(), 0)
  assert.equal(fs.readFileSync(outside, "utf8"), "theirs")
  const elsewhere = path.join(top, "elsewhere")
  fs.renameSync(dir, elsewhere)
  fs.rmSync(path.join(elsewhere, "state.json"))
  fs.symlinkSync(elsewhere, dir)
  assert.notEqual(setup(), 0)
  assert.deepEqual(fs.readdirSync(elsewhere), [])
})

test("saving state replaces a link and leaves its target alone", t => {
  const top = fs.mkdtempSync(path.join(os.tmpdir(), "guide-test-"))
  t.after(() => fs.rmSync(top, { recursive: true }))
  const dir = path.join(top, "state dir"), file = path.join(dir, "state.json"), outside = path.join(top, "outside")
  const save = lines => run(M.stateSaveCommand(dir, lines)).status
  assert.notEqual(save(["{}"]), 0)
  fs.mkdirSync(dir)
  const favorites = Array.from({ length: 500 }, (_, i) => String(i).padEnd(256, "é"))
  const text = JSON.stringify({ favorites, seenVersion: "$(id) %s" }, null, 2)
  assert.equal(save(text.split("\n")), 0)
  assert.equal(fs.readFileSync(file, "utf8"), text + "\n")
  fs.writeFileSync(outside, "theirs")
  fs.rmSync(file)
  fs.symlinkSync(outside, file)
  assert.equal(save(["{}"]), 0)
  assert.ok(fs.lstatSync(file).isFile())
  assert.equal(fs.readFileSync(file, "utf8"), "{}\n")
  assert.equal(fs.readFileSync(outside, "utf8"), "theirs")
  assert.deepEqual(fs.readdirSync(dir), ["state.json"])
  // Nothing is left behind when it can't be put in place.
  fs.rmSync(file)
  fs.mkdirSync(file)
  assert.notEqual(save(["{}"]), 0)
  assert.deepEqual(fs.readdirSync(dir), ["state.json"])
  const elsewhere = path.join(top, "elsewhere")
  fs.renameSync(dir, elsewhere)
  fs.symlinkSync(elsewhere, dir)
  assert.notEqual(save(["{}"]), 0)
})

test("swapping the state directory can't redirect a write", t => {
  const top = fs.mkdtempSync(path.join(os.tmpdir(), "guide-test-"))
  t.after(() => fs.rmSync(top, { recursive: true }))
  const dir = path.join(top, "state"), moved = path.join(top, "moved"), theirs = path.join(top, "theirs")
  const swap = `mv -T "${dir}" "${moved}"; ln -s "${theirs}" "${dir}"\n`
  const commands = { setup: () => M.stateSetupCommand(dir), save: () => M.stateSaveCommand(dir, ["new"]) }
  for (const [name, command] of Object.entries(commands)) {
    // Before the directory is entered, after it is checked, and before the file is put in place.
    for (const [step, stops] of [["above=", true], ["new=", false], [name === "save" ? "printf" : "  echo", false]]) {
      for (const each of [dir, moved, theirs]) fs.rmSync(each, { recursive: true, force: true })
      fs.mkdirSync(dir)
      fs.mkdirSync(theirs)
      if (name === "save") fs.writeFileSync(path.join(theirs, "state.json"), "theirs")
      const before = fs.readdirSync(theirs)
      const argv = command()
      assert.ok(argv[2].includes(step))
      argv[2] = argv[2].replace(step, () => swap + step)
      assert.equal(run(argv).status !== 0, stops, name + " " + step)
      assert.ok(fs.lstatSync(dir).isSymbolicLink())
      assert.deepEqual(fs.readdirSync(theirs), before)
      if (name === "save") assert.equal(fs.readFileSync(path.join(theirs, "state.json"), "utf8"), "theirs")
      assert.deepEqual(fs.readdirSync(moved), stops ? [] : ["state.json"])
    }
  }
})

test("the state directory is the user's alone", t => {
  const top = fs.mkdtempSync(path.join(os.tmpdir(), "guide-test-"))
  t.after(() => fs.rmSync(top, { recursive: true }))
  const real = path.join(top, "real"), dir = path.join(top, "link", "state")
  const mode = () => fs.statSync(dir).mode & 0o777
  fs.mkdirSync(real)
  fs.symlinkSync(real, path.join(top, "link"))
  assert.equal(run(M.stateSetupCommand(dir)).status, 0)
  assert.equal(mode(), 0o700)
  for (const command of [M.stateSetupCommand(dir), M.stateSaveCommand(dir, ["{}"])]) {
    fs.chmodSync(dir, 0o777)
    assert.equal(run(command).status, 0)
    assert.equal(mode(), 0o755)
  }
  assert.notEqual(run(M.stateSaveCommand("relative/state", ["{}"])).status, 0)
  // Someone else's directory, even one that anybody can write to.
  if (process.getuid() !== 0) {
    assert.notEqual(run(M.stateSetupCommand("/tmp")).status, 0)
    assert.notEqual(run(M.stateSaveCommand("/tmp", ["{}"])).status, 0)
    assert.ok(!fs.existsSync("/tmp/state.json"))
  }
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
