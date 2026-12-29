.pragma library

// Everything the guide works out, kept free of QML so tests/ can check it.

var RELEASES = "https://github.com/omacom/omarchy/releases"
var MAX_FAVORITES = 500
var MAX_CHORDS = 16

// ---- Commands the guide runs to look at the system

var PROBE_SECONDS = 10
var PROBE_BYTES = 256 * 1024

// Runs a script in a login shell, for at most PROBE_SECONDS and PROBE_BYTES.
// It prints everything or nothing: late or oversized output is dropped here,
// before it reaches the shell's memory. timeout stops the helpers too.
function probeCommand(script, args) {
  return ["timeout", "-k", "2", String(PROBE_SECONDS), "bash", "-c",
    'max=$1; shift\n' +
    'out=$(bash -lc "$@" | head -c "$((max + 1))")\n' +
    'LC_ALL=C\n' +
    '(( ${#out} <= max )) && printf "%s\\n" "$out"',
    "bash", String(PROBE_BYTES), script, "bash"].concat(args || [])
}

// Enters the state directory once and checks where that led, so the scripts
// below use only names inside it: swapping the path later can't send them
// elsewhere. It has to be the user's own directory and not a link, though the
// ones above it may be links. Nobody else may put files in it.
var ENTER_STATE_DIR =
  '[[ $1 == /* ]] && cd -P -- "${1%/*}/" || exit 1\n' +
  'above=$(env pwd -P) && cd -P -- "./${1##*/}" || exit 1\n' +
  '[[ $(env pwd -P) == "${above%/}/${1##*/}" && -O . ]] && chmod go-w . || exit 1\n'

// Makes the state file if there is none. ln never replaces or follows what is
// already at that name, so a dangling link or a file made meanwhile is safe.
// Fails when the file is a link or someone else's.
function stateSetupCommand(dir) {
  return ["bash", "-c",
    'mkdir -p -m 700 -- "$1" || exit 1\n' + ENTER_STATE_DIR +
    'if [[ ! -e state.json && ! -L state.json ]]; then\n' +
    '  new=$(mktemp ./.state.XXXXXX) || exit 1\n' +
    '  echo "{}" >"$new" && ln -T "$new" state.json 2>/dev/null\n' +
    '  rm -f "$new"\n' +
    'fi\n' +
    '[[ -f state.json && ! -L state.json && -O state.json ]]',
    "bash", dir]
}

// Replaces the state file with a new one. A rename takes the place of a link
// at that name; Qt's own atomic writes would follow it and replace its target.
// Each line is an argument of its own, to stay under the limit for one.
function stateSaveCommand(dir, lines) {
  return ["bash", "-c", ENTER_STATE_DIR +
    'new=$(mktemp ./.state.XXXXXX) || exit 1\n' +
    'printf "%s\\n" "${@:2}" >"$new" && mv -fT "$new" state.json && exit\n' +
    'rm -f "$new"\n' +
    'exit 1',
    "bash", dir].concat(lines)
}

// ---- Omarchy version and its release notes

// "4.6.3-1" -> "4.6.3", "4.7.0rc1-1" -> "4.7.0-rc1". A development build has
// no release of its own, so it gives "".
function releaseVersion(raw) {
  var match = /^(\d+\.\d+\.\d+)(?:[._-]?rc[.-]?(\d+))?(?:-\d+(?:\.\d+)?)?$/.exec(String(raw || "").trim())
  if (!match) return ""
  return match[1] + (match[2] ? "-rc" + match[2] : "")
}

// The notes for that version, or the list of releases when there are none.
function releaseNotesUrl(version) {
  var clean = releaseVersion(version)
  return clean ? RELEASES + "/tag/v" + clean : RELEASES
}

// Whether something that arrived in "4.6" is still news on this version.
function isNew(since, version) {
  return !!since && releaseVersion(version).split(".").slice(0, 2).join(".") === since
}

// ---- Saved state

function parseState(raw) {
  var state = { favorites: [], seenVersion: "", view: "cards" }
  var parsed = null
  try { parsed = JSON.parse(raw) } catch (e) { return state }
  if (!parsed || typeof parsed !== "object") return state
  if (Array.isArray(parsed.favorites)) {
    for (var i = 0; i < parsed.favorites.length && state.favorites.length < MAX_FAVORITES; i++) {
      var id = parsed.favorites[i]
      if (typeof id === "string" && id.length > 0 && id.length <= 256 && state.favorites.indexOf(id) < 0)
        state.favorites.push(id)
    }
  }
  if (parsed.view === "list") state.view = "list"
  if (typeof parsed.seenVersion === "string") state.seenVersion = releaseVersion(parsed.seenVersion)
  return state
}

function toggled(list, id) {
  var next = list.filter(function(item) { return item !== id })
  if (next.length === list.length) next.push(id)
  return next
}

// ---- Shortcuts, from `omarchy-menu-keybindings --records`

var KEY_NAMES = {
  RETURN: "Enter", ESCAPE: "Esc", COMMA: ",", PERIOD: ".", SLASH: "/", MINUS: "-", EQUAL: "=",
  BRACKETLEFT: "[", BRACKETRIGHT: "]", BACKSLASH: "\\", SEMICOLON: ";", APOSTROPHE: "'", PRINT: "Print Screen",
  XF86CALCULATOR: "Calculator key", XF86POWEROFF: "Power button", XF86AUDIOMUTE: "Mute key", XF86DISPLAY: "Display key"
}

function keyName(key) {
  var upper = key.toUpperCase()
  if (KEY_NAMES[upper]) return KEY_NAMES[upper]
  if (/^XF86/.test(upper)) return key.slice(4)
  if (key.length < 2 || /^F\d+$/.test(upper)) return upper
  return upper.charAt(0) + key.slice(1).toLowerCase()
}

// "SUPER SHIFT + F" -> "Super + Shift + F"
function chordLabel(chord) {
  return chord.split(/[\s+]+/).filter(function(part) { return part !== "" }).map(keyName).join(" + ")
}

// The same action can be written several ways; reduce each to what it runs.
function normalAction(arg) {
  var action = String(arg || "").trim()
  var routed = /^hl\.dsp\.global\("omarchy:(.+)"\)$/.exec(action)
  if (routed) return routed[1]
  var web = /^omarchy-launch-(?:or-focus-)?webapp .*?'(https?:\/\/[^']+)'$/.exec(action)
  if (web) return web[1]
  return action.replace(/^uwsm-app -- /, "")
}

// { action: ["Super + F", ...] }
function parseBindings(raw) {
  var map = Object.create(null)
  String(raw || "").split("\n").forEach(function(line) {
    var fields = line.split("\t")
    var arrow = fields[0].indexOf(" → ")
    if (fields.length < 3 || arrow < 0 || !fields[2]) return
    var action = normalAction(fields.slice(2).join("\t"))
    if (!map[action]) map[action] = []
    fields[0].slice(0, arrow).split(" / ").forEach(function(chord) {
      var label = chordLabel(chord)
      if (label && map[action].length < MAX_CHORDS && map[action].indexOf(label) < 0) map[action].push(label)
    })
  })
  return map
}

// An entry's shortcuts that are really bound: [{ label, keys }]
function shortcutsFor(entry, bindings) {
  var found = []
  ;(entry.shortcuts || []).forEach(function(shortcut) {
    var keys = bindings[shortcut.action]
    if (keys && keys.length) found.push({ label: shortcut.label || "", keys: keys })
  })
  return found
}

// The window shortcuts that are really bound, one chord each: [{ label, keys }]
function tipsFor(tips, bindings) {
  return (tips || []).filter(function(tip) { return bindings[tip.action] && bindings[tip.action].length })
    .map(function(tip) { return { label: tip.label, keys: bindings[tip.action].slice(0, 1) } })
}

// ---- What is on this system

// The things the probe script has to look for.
function neededChecks(entries) {
  var checks = []
  entries.forEach(function(entry) {
    var wanted = (entry.needs || []).slice()
    if (entry.installs) wanted.push("cmd:" + entry.installs)
    wanted.forEach(function(check) { if (checks.indexOf(check) < 0) checks.push(check) })
  })
  return checks
}

function parseChecks(raw) {
  var present = Object.create(null)
  String(raw || "").split("\n").forEach(function(line) { if (line) present[line] = true })
  return present
}

function isAvailable(entry, system) {
  if ((entry.needs || []).some(function(check) { return !system.present[check] })) return false
  if (entry.desktop && system.desktop[entry.desktop]) return true
  // A web app without a launcher still counts while a key opens it.
  if (entry.webapp) return shortcutsFor(entry, system.bindings).length > 0
  return !entry.desktop
}

// The catalog and the user's other apps as one list of rows.
//   system.present   what the probe found
//   system.desktop   desktop id -> { id, name, comment, icon }
//   system.hidden    desktop ids Omarchy keeps out of its launcher
//   system.bindings  from parseBindings
//   system.version   the Omarchy version, for what counts as new
function buildEntries(catalog, system) {
  var claimed = Object.create(null)
  var rows = catalog.entries.map(function(entry) {
    var app = entry.desktop ? system.desktop[entry.desktop] : null
    if (entry.desktop) claimed[entry.desktop] = true
    return {
      id: entry.id, category: entry.category, name: entry.name, description: entry.description,
      features: entry.features || [], command: entry.command || "", icon: app ? app.icon : "",
      shortcuts: shortcutsFor(entry, system.bindings),
      available: isAvailable(entry, system),
      isNew: isNew(entry.since, system.version),
      installs: !!entry.installs && !system.present["cmd:" + entry.installs],
      launch: launchFor(entry, !!app)
    }
  })
  var names = rows.filter(function(row) { return row.available }).map(function(row) { return row.name.toLowerCase() })
  var others = []
  for (var id in system.desktop) {
    var other = system.desktop[id]
    if (claimed[id] || system.hidden[id] || !other.name || names.indexOf(other.name.toLowerCase()) >= 0) continue
    others.push({
      id: "app:" + id, category: "yours", name: other.name, description: other.comment || "", features: [], command: "",
      icon: other.icon, shortcuts: [], available: true, isNew: false, installs: false, launch: ["uwsm-app", "--", "gtk-launch", "--", id + ".desktop"]
    })
  }
  others.sort(function(a, b) { return a.name.toLowerCase() < b.name.toLowerCase() ? -1 : 1 })
  return rows.concat(others)
}

var TERMINAL = ["uwsm-app", "--", "xdg-terminal-exec", "--app-id=org.omarchy.terminal", "-e", "bash", "-c"]

// The argv that opens an entry, or null when there is nothing to open. Only
// the fixed scripts below are read by a shell; everything else is an argument.
function launchFor(entry, hasApp) {
  if (hasApp) return ["uwsm-app", "--", "gtk-launch", "--", entry.desktop + ".desktop"]
  if (entry.webapp) return ["omarchy-launch-webapp", entry.webapp]
  if (entry.shell) return ["bash", "-c", entry.shell]
  if (!entry.run) return null
  if (entry.terminal === "help")
    return TERMINAL.concat(['tldr "$1" 2>/dev/null || "$1" --help 2>&1 | head -60; echo; exec bash', "bash", entry.run[0]])
  if (entry.terminal === "run") return TERMINAL.concat(['"$@"; echo; exec bash', "bash"], entry.run)
  return entry.run
}

// ---- Browsing and searching

function searchText(row) {
  return [row.name, row.description, row.features.join(" "), row.command,
    row.shortcuts.map(function(s) { return s.label + " " + s.keys.join(" ") }).join(" ")].join(" ").toLowerCase()
}

// -1 when a word is missing, else higher for a better match.
function score(row, query) {
  var words = query.toLowerCase().trim().split(/\s+/)
  var text = searchText(row)
  if (!words.every(function(word) { return text.indexOf(word) >= 0 })) return -1
  var at = row.name.toLowerCase().indexOf(words.join(" "))
  return at === 0 ? 3 : at > 0 ? 2 : row.name.toLowerCase().indexOf(words[0]) >= 0 ? 1 : 0
}

function inCategory(row, category, favorites) {
  if (category === "missing") return !row.available
  if (!row.available) return false
  if (category === "all") return true
  if (category === "favorites") return favorites.indexOf(row.id) >= 0
  if (category === "new") return row.isNew
  return row.category === category
}

// The rows to list. Each comes with the section it stands under, "" for none.
// A search looks everywhere, so a category never hides a match.
function visibleRows(rows, category, query, favorites) {
  if (query.trim() !== "") {
    return rows.map(function(row, index) { return { row: row, index: index, score: score(row, query) - (row.available ? 0 : 0.5) } })
      .filter(function(hit) { return hit.score >= -0.5 && score(hit.row, query) >= 0 })
      .sort(function(a, b) { return b.score - a.score || a.index - b.index })
      .map(function(hit) { return { row: hit.row, section: "" } })
  }
  var listed = rows.filter(function(row) { return inCategory(row, category, favorites) })
  if (category === "favorites")
    listed.sort(function(a, b) { return favorites.indexOf(a.id) - favorites.indexOf(b.id) })
  if (category !== "all") return listed.map(function(row) { return { row: row, section: "" } })
  // "All" starts with the favorites, then what's new, then everything else.
  function under(section) { return function(row) { return { row: row, section: section || row.category } } }
  return rows.filter(function(row) { return inCategory(row, "favorites", favorites) })
    .sort(function(a, b) { return favorites.indexOf(a.id) - favorites.indexOf(b.id) }).map(under("favorites"))
    .concat(listed.filter(function(row) { return row.isNew }).map(under("new")),
      listed.filter(function(row) { return !row.isNew }).map(under("")))
}

function countIn(rows, category, favorites) {
  return rows.filter(function(row) { return inCategory(row, category, favorites) }).length
}

// ---- The card view

// The rows laid out as lines of cards, each section starting a line of its own:
//   { heading, count, cells: [{ row, index }] }
// index is the place in rows. heading is "" except on a section's first line;
// title heads rows that carry no section, "" for no heading.
function cardLines(rows, columns, title) {
  var lines = [], first = null, section = null
  rows.forEach(function(item, index) {
    var current = item.section || title
    var line = lines[lines.length - 1]
    if (section !== current || line.cells.length >= columns) {
      line = { heading: section !== current ? current : "", count: 0, cells: [] }
      if (section !== current) first = line
      section = current
      lines.push(line)
    }
    line.cells.push({ row: item.row, index: index })
    first.count++
  })
  return lines
}

function lineOf(lines, index) {
  for (var i = 0; i < lines.length; i++) {
    var cells = lines[i].cells
    if (cells.length && index <= cells[cells.length - 1].index) return i
  }
  return -1
}

// The card above or below, in the same column where there is one.
function cardBeside(lines, index, step) {
  var at = lineOf(lines, index)
  if (at < 0) return 0
  var next = lines[at + step]
  if (!next) return index
  return next.cells[Math.min(index - lines[at].cells[0].index, next.cells.length - 1)].index
}
