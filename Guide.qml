import QtQuick
import Quickshell
import Quickshell.Io
import qs.Commons
import "Model.js" as Model

// What the guide knows: the catalog, what this system has, and the favorites.
// Nothing runs in the background; refresh() looks again when the panel opens.
Item {
  id: root
  visible: false

  property bool active: false
  readonly property string omarchyPath: Quickshell.env("OMARCHY_PATH") || "/usr/share/omarchy"
  readonly property string stateDir: (Quickshell.env("XDG_STATE_HOME") || Quickshell.env("HOME") + "/.local/state") + "/omarchy-guide"

  property string version: ""
  property var favorites: []
  property string seenVersion: ""
  property string view: "cards"
  property bool stateLoaded: false
  property var unsaved: null
  property var present: ({})
  property var bindings: ({})
  property bool probed: false

  readonly property var catalog: {
    try { return JSON.parse(catalogFile.text()) } catch (e) { return { categories: [], entries: [], tips: [] } }
  }
  readonly property var hiddenApps: {
    var ids = ({})
    hidesFile.text().split("\n").forEach(function(line) {
      var id = line.trim().replace(/\.desktop$/, "")
      if (id) ids[id] = true
    })
    return ids
  }
  readonly property var desktopApps: {
    var apps = ({})
    if (!root.active) return apps
    var values = DesktopEntries.applications.values
    for (var i = 0; i < values.length; i++) {
      var app = values[i]
      if (app && app.id) apps[app.id] = { name: String(app.name || ""), comment: String(app.comment || app.genericName || ""), icon: String(app.icon || "") }
    }
    return apps
  }
  readonly property var entries: root.probed
    ? Model.buildEntries(root.catalog, { present: root.present, desktop: root.desktopApps, hidden: root.hiddenApps, bindings: root.bindings, version: root.version })
    : []

  readonly property var tips: Model.tipsFor(root.catalog.tips, root.bindings)
  // "4.6.3" -> "4.6"
  readonly property string series: root.version.split(".").slice(0, 2).join(".")

  readonly property bool hasNews: stateLoaded && version !== "" && seenVersion !== "" && version !== seenVersion

  function refresh() {
    root.active = true
    if (!versionProbe.running) versionProbe.running = true
    if (!systemProbe.running) systemProbe.running = true
    if (!bindingProbe.running) bindingProbe.running = true
  }

  function toggleFavorite(id) {
    if (!root.stateLoaded) return
    root.favorites = Model.toggled(root.favorites, id)
    save()
  }

  function setView(view) {
    if (!root.stateLoaded) return
    root.view = view
    save()
  }

  function copy(text) { Util.execArgv(["wl-copy", "--", text]) }

  function open(entry) {
    if (entry && entry.launch && (entry.available || entry.installs)) Util.execArgv(entry.launch)
  }

  function openReleaseNotes() {
    Util.execArgv(["xdg-open", Model.releaseNotesUrl(root.version)])
    markSeen()
  }

  function markSeen() {
    if (!root.stateLoaded || root.version === "" || root.seenVersion === root.version) return
    root.seenVersion = root.version
    save()
  }

  function save() {
    root.unsaved = JSON.stringify({ favorites: root.favorites, seenVersion: root.seenVersion, view: root.view }, null, 2).split("\n")
    writeUnsaved()
  }

  // One write at a time. A change made meanwhile waits for the one under way.
  function writeUnsaved() {
    if (stateSave.running || !root.unsaved) return
    stateSave.command = Model.stateSaveCommand(root.stateDir, root.unsaved)
    root.unsaved = null
    stateSave.running = true
  }

  function loadState() {
    // What is on disk is about to change; it is read again after the write.
    if (stateSave.running || root.unsaved) return
    var state = Model.parseState(stateFile.text())
    root.favorites = state.favorites
    root.seenVersion = state.seenVersion
    root.view = state.view
    root.stateLoaded = true
    noteFirstRun()
  }

  // A new user hasn't missed a release, so the dot starts from the next one.
  function noteFirstRun() {
    if (root.stateLoaded && root.seenVersion === "") markSeen()
  }

  Component.onCompleted: stateSetup.running = true

  FileView {
    id: catalogFile
    path: decodeURIComponent(String(Qt.resolvedUrl("data/catalog.json")).replace(/^file:\/\//, ""))
    blockLoading: true
  }

  FileView {
    id: hidesFile
    path: root.omarchyPath + "/default/omarchy/launcher.hides"
    blockLoading: true
    printErrors: false
  }

  // Every monitor's bar has its own copy of the widget; watching the file
  // keeps them in step. It is only read here; stateSave writes it.
  FileView {
    id: stateFile
    path: ""
    watchChanges: true
    printErrors: false
    onFileChanged: reload()
    onLoaded: root.loadState()
  }

  Process {
    id: stateSetup
    command: Model.stateSetupCommand(root.stateDir)
    onExited: function(code) {
      if (code === 0) stateFile.path = root.stateDir + "/state.json"
      else console.warn("Omarchy Guide: can't use " + root.stateDir + "/state.json, so favorites won't be saved")
      versionProbe.running = true
    }
  }

  Process {
    id: stateSave
    onExited: function(code) {
      if (code !== 0) console.warn("Omarchy Guide: couldn't save " + root.stateDir + "/state.json")
      if (root.unsaved) root.writeUnsaved()
      else stateFile.reload()
    }
  }

  Process {
    id: versionProbe
    command: Model.probeCommand("omarchy-version")
    stdout: StdioCollector {
      onStreamFinished: {
        if (text === "") return
        root.version = Model.releaseVersion(text)
        root.noteFirstRun()
      }
    }
  }

  // A probe that is stopped or prints too much gives "", and what was known
  // before is kept.

  // Prints back each check that holds. The checks come from the catalog.
  Process {
    id: systemProbe
    command: Model.probeCommand(`root=$1; shift
      for check in "$@"; do
        what=\${check#*:}
        case $check in
          cmd:*) command -v -- "$what" >/dev/null ;;
          path:*) [[ -e $root/$what ]] ;;
          glob:*) compgen -G "$what" >/dev/null ;;
          *) false ;;
        esac && printf "%s\\n" "$check"
      done; true`, [root.omarchyPath].concat(Model.neededChecks(root.catalog.entries)))
    stdout: StdioCollector {
      onStreamFinished: {
        if (text !== "") root.present = Model.parseChecks(text)
        root.probed = true
      }
    }
  }

  Process {
    id: bindingProbe
    command: Model.probeCommand("omarchy-menu-keybindings --records")
    stdout: StdioCollector { onStreamFinished: if (text !== "") root.bindings = Model.parseBindings(text) }
  }
}
