import QtQuick
import Quickshell
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "Model.js" as Model

// Categories beside every entry as cards, or beside a list and the chosen entry.
Item {
  id: root

  required property var guide
  required property var strings
  property bool opened: true
  property alias searchField: search

  property string category: "all"
  property int selectedIndex: 0

  signal closeRequested()
  signal switchRequested(int direction)

  readonly property bool cards: guide.view === "cards"
  readonly property color ink: Commons.Color.popups.text
  readonly property color dim: Util.alpha(ink, 0.65)
  readonly property var categories: ["all", "favorites", "new"]
    .concat(guide.catalog.categories.map(function(c) { return c.id }), ["yours", "missing"])
    .filter(function(id) { return id === "all" || id === "favorites" || Model.countIn(root.guide.entries, id, root.guide.favorites) > 0 })
  readonly property var rows: Model.visibleRows(guide.entries, category, search.text, guide.favorites)
  readonly property var selected: rows.length > 0 ? rows[Math.max(0, Math.min(selectedIndex, rows.length - 1))].row : null
  readonly property bool canOpen: !!selected && openText(selected) !== ""

  onOpenedChanged: {
    if (!opened) return
    search.text = ""
    category = "all"
    choose(0)
  }

  function choose(index) {
    selectedIndex = Math.max(0, Math.min(index, rows.length - 1))
    if (cards) grid.reveal(selectedIndex)
    else list.positionViewAtIndex(selectedIndex, selectedIndex === 0 ? ListView.Beginning : ListView.Contain)
  }

  function chooseCategory(id) {
    search.text = ""
    category = id
    choose(0)
  }

  function stepCategory(step) {
    var at = categories.indexOf(category)
    chooseCategory(categories[(at + step + categories.length) % categories.length])
  }

  // Up and down keep to a column of cards; the list has only one.
  function step(lines) {
    if (!cards) { choose(selectedIndex + lines); return }
    var next = selectedIndex
    for (var i = 0; i < Math.abs(lines); i++) next = grid.beside(next, lines > 0 ? 1 : -1)
    choose(next)
  }

  function toggleView() {
    guide.setView(cards ? "list" : "cards")
    Qt.callLater(function() { root.choose(root.selectedIndex) })
  }

  // What the button that opens an entry says, "" when there is nothing to open.
  function openText(row) {
    if (!row.launch || !row.available) return ""
    return strings.t(row.installs ? "install" : row.category === "cli" ? "tryIt" : "open")
  }

  function categoryTitle(id) {
    var title = strings.t("category." + id)
    return id === "new" ? title.arg(guide.series) : title
  }

  function formatCount(count) { return Commons.I18n.formatNumber(count) }

  function openSelected() {
    if (!canOpen) return
    guide.open(selected)
    closeRequested()
  }

  // Starring adds or removes a row in "All", so stay on the same app, and
  // keep its card where it was.
  function starSelected() {
    if (!selected) return
    var id = selected.id
    var section = rows[selectedIndex] ? rows[selectedIndex].section : ""
    var top = cards ? grid.topOf(selectedIndex) : null
    guide.toggleFavorite(id)
    var target = -1
    for (var i = 0; i < rows.length; i++) {
      if (rows[i].row.id !== id) continue
      target = i
      if (rows[i].section === section) break
    }
    choose(target >= 0 ? target : selectedIndex)
    if (cards && target >= 0) grid.holdAt(target, top)
  }

  function iconSource(icon) {
    if (!icon) return ""
    return icon.charAt(0) === "/" ? Util.fileUrl(icon) : Quickshell.iconPath(icon, true)
  }

  function categoryGlyph(id) {
    return ({ favorites: "󰓎", new: "\u{F0674}", originals: "󰆌", desktop: "󰨇", everyday: "󰚡", media: "󰥶", tui: "󰆍", cli: "󰞷",
      web: "󰖟", system: "󰢻", yours: "󰀓", missing: "󰮏" })[id] || "󰀻"
  }

  component Label: Text {
    textFormat: Text.PlainText
    color: root.ink
    font.family: Style.font.family
    font.pixelSize: Style.font.body
  }

  Item {
    id: keys
    Keys.onPressed: function(event) {
      var ctrl = event.modifiers & Qt.ControlModifier
      event.accepted = true
      if (event.key === Qt.Key_Escape) {
        if (search.text !== "") { search.text = ""; root.choose(0) }
        else root.closeRequested()
      }
      else if (event.key === Qt.Key_Down) root.step(1)
      else if (event.key === Qt.Key_Up) root.step(-1)
      else if (event.key === Qt.Key_PageDown) root.step(root.cards ? 2 : 10)
      else if (event.key === Qt.Key_PageUp) root.step(root.cards ? -2 : -10)
      else if (event.key === Qt.Key_Right || event.key === Qt.Key_Left) {
        var forward = Util.readingKey(event) === Qt.Key_Right ? 1 : -1
        if (root.cards && !ctrl) root.choose(root.selectedIndex + forward)
        else root.stepCategory(forward)
      }
      else if (event.key === Qt.Key_G && ctrl) root.toggleView()
      else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) root.openSelected()
      else if (event.key === Qt.Key_D && ctrl) root.starSelected()
      else if (event.key === Qt.Key_Tab) root.switchRequested(1)
      else if (event.key === Qt.Key_Backtab) root.switchRequested(-1)
      else event.accepted = false
    }
  }

  // ---- Search and release notes
  Item {
    id: header
    width: parent.width
    height: Style.space(34)

    BorderSurface {
      id: searchBox
      anchors { left: parent.left; right: viewButton.left; rightMargin: Style.spacing.xl; top: parent.top; bottom: parent.bottom }
      radius: Style.cornerRadius
      color: Style.normalFillFor(root.ink, Commons.Color.accent)
      borderSpec: Border.controlSpec("focus", root.ink, Commons.Color.accent)

      Label {
        id: searchIcon
        anchors { left: parent.left; leftMargin: Style.spacing.xl; verticalCenter: parent.verticalCenter }
        text: "󰍉"
        color: root.dim
        font.pixelSize: Style.font.icon
      }
      FilterInput {
        id: search
        anchors { left: searchIcon.right; right: parent.right; margins: Style.spacing.lg; verticalCenter: parent.verticalCenter }
        keyHandler: keys
        maximumLength: 100
        color: root.ink
        font.family: Style.font.family
        font.pixelSize: Style.font.subtitle
        onTextChanged: root.choose(0)

        Label {
          anchors.verticalCenter: parent.verticalCenter
          visible: search.text === "" && search.preeditText === ""
          text: root.strings.t("search")
          color: root.dim
          font.pixelSize: Style.font.subtitle
        }
      }
      MouseArea {
        anchors.fill: parent
        cursorShape: Qt.IBeamCursor
        onClicked: search.forceActiveFocus()
      }
    }

    Button {
      id: viewButton
      anchors { right: notes.left; rightMargin: Style.spacing.xl; top: parent.top; bottom: parent.bottom }
      bordered: true
      foreground: root.ink
      iconText: root.cards ? "\u{F0572}" : "\u{F0570}"
      tooltipText: root.strings.t(root.cards ? "viewList" : "viewCards")
      onClicked: root.toggleView()
    }

    Button {
      id: notes
      anchors { right: parent.right; top: parent.top; bottom: parent.bottom }
      bordered: true
      selected: root.guide.hasNews
      foreground: root.ink
      iconText: "󰏌"
      text: root.guide.version !== "" ? root.strings.t("releaseNotes").arg(root.guide.version) : root.strings.t("releases")
      onClicked: {
        root.guide.openReleaseNotes()
        root.closeRequested()
      }
    }
  }

  // ---- Categories
  Column {
    id: sidebar
    anchors { left: parent.left; top: header.bottom; topMargin: Style.spacing.panelGap }
    width: Style.space(180)
    spacing: Style.spacing.xxs

    Repeater {
      model: root.categories
      CursorSurface {
        id: categoryRow
        required property string modelData
        width: sidebar.width
        height: Style.spacing.popupRowHeight
        foreground: root.ink
        current: search.text === "" && root.category === modelData
        hasCursor: categoryMouse.containsMouse

        Label {
          id: categoryIcon
          anchors { left: parent.left; leftMargin: Style.spacing.lg; verticalCenter: parent.verticalCenter }
          width: Style.space(20)
          text: root.categoryGlyph(categoryRow.modelData)
          color: root.dim
        }
        Label {
          anchors { left: categoryIcon.right; leftMargin: Style.spacing.sm; right: categoryCount.left; verticalCenter: parent.verticalCenter }
          text: categoryRow.modelData === "new" ? root.strings.t("category.newShort").arg(root.guide.series) : root.categoryTitle(categoryRow.modelData)
          elide: Text.ElideRight
        }
        Label {
          id: categoryCount
          anchors { right: parent.right; rightMargin: Style.spacing.lg; verticalCenter: parent.verticalCenter }
          text: root.formatCount(Model.countIn(root.guide.entries, categoryRow.modelData, root.guide.favorites))
          color: root.dim
          font.pixelSize: Style.font.caption
        }
        MouseArea {
          id: categoryMouse
          anchors.fill: parent
          hoverEnabled: true
          onClicked: root.chooseCategory(categoryRow.modelData)
        }
      }
    }
  }

  // ---- The cards
  CardGrid {
    id: grid
    visible: root.cards
    panel: root
    anchors { left: sidebar.right; leftMargin: Style.spacing.panelGap; right: parent.right; top: sidebar.top; bottom: hint.top; bottomMargin: Style.spacing.lg }
    rows: root.cards ? root.rows : []
    title: search.text.trim() !== "" || root.category === "all" ? "" : root.category
    showTips: root.category === "all" && search.text.trim() === ""
  }

  // ---- The list
  ListView {
    id: list
    visible: !root.cards
    anchors { left: sidebar.right; leftMargin: Style.spacing.panelGap; top: sidebar.top; bottom: hint.top; bottomMargin: Style.spacing.lg }
    width: Math.round((parent.width - sidebar.width - Style.spacing.panelGap * 2) * 0.46)
    clip: true
    boundsBehavior: Flickable.StopAtBounds
    model: root.cards ? [] : root.rows
    WheelScroll { flickable: list }

    delegate: Item {
      id: item
      required property int index
      required property var modelData
      readonly property var row: modelData.row
      readonly property bool headed: modelData.section !== "" && (index === 0 || !root.rows[index - 1] || root.rows[index - 1].section !== modelData.section)
      width: list.width
      height: surface.height + (headed ? heading.height : 0)

      Item {
        id: heading
        visible: item.headed
        width: parent.width
        height: Style.space(28)
        PanelSectionHeader {
          anchors { left: parent.left; leftMargin: Style.spacing.lg; bottom: parent.bottom; bottomMargin: Style.spacing.sm }
          foreground: root.ink
          text: item.headed ? root.categoryTitle(item.modelData.section) : ""
        }
      }

      CursorSurface {
        id: surface
        anchors.bottom: parent.bottom
        width: parent.width
        height: Style.space(34)
        foreground: root.ink
        current: item.index === root.selectedIndex
        hasCursor: rowMouse.containsMouse
        opacity: item.row.available ? 1 : 0.6

        EntryIcon {
          id: rowIcon
          anchors { left: parent.left; leftMargin: Style.spacing.lg; verticalCenter: parent.verticalCenter }
          size: Style.space(20)
          source: root.iconSource(item.row.icon)
          glyph: root.categoryGlyph(item.row.category)
          color: root.dim
        }
        Label {
          anchors { left: rowIcon.right; leftMargin: Style.spacing.xl; right: rowStar.left; rightMargin: Style.spacing.sm; verticalCenter: parent.verticalCenter }
          text: item.row.name
          elide: Text.ElideRight
        }
        Label {
          id: rowStar
          anchors { right: parent.right; rightMargin: Style.spacing.lg; verticalCenter: parent.verticalCenter }
          visible: root.guide.favorites.indexOf(item.row.id) >= 0
          text: "󰓎"
          color: Commons.Color.accent
        }
        MouseArea {
          id: rowMouse
          anchors.fill: parent
          hoverEnabled: true
          onClicked: root.choose(item.index)
          onDoubleClicked: root.openSelected()
        }
      }
    }
  }

  Label {
    visible: root.rows.length === 0 && root.guide.probed
    anchors { left: list.left; top: list.top }
    width: root.cards ? grid.width : list.width
    padding: Style.spacing.xl
    wrapMode: Text.WordWrap
    color: root.dim
    text: root.strings.t(search.text !== "" ? "emptySearch" : root.category === "favorites" ? "emptyFavorites" : "empty")
  }

  // ---- The chosen entry
  Item {
    id: detail
    visible: !root.cards && !!root.selected
    anchors { left: list.right; leftMargin: Style.spacing.panelGap; right: parent.right; top: sidebar.top; bottom: list.bottom }
    readonly property var row: root.selected || ({ id: "", name: "", description: "", features: [], shortcuts: [], command: "", icon: "", category: "", available: true, installs: false })
    readonly property bool starred: root.guide.favorites.indexOf(row.id) >= 0

    Flickable {
      id: detailScroll
      anchors { left: parent.left; right: parent.right; top: parent.top; bottom: actions.top; bottomMargin: Style.spacing.lg }
      contentHeight: detailColumn.implicitHeight
      clip: true
      boundsBehavior: Flickable.StopAtBounds
      WheelScroll { flickable: detailScroll }

      Column {
        id: detailColumn
        width: parent.width
        spacing: Style.spacing.xl

        Row {
          width: parent.width
          spacing: Style.spacing.xl
          EntryIcon {
            id: detailIcon
            size: Style.space(36)
            source: root.iconSource(detail.row.icon)
            glyph: root.categoryGlyph(detail.row.category)
            color: root.ink
          }
          Label {
            anchors.verticalCenter: parent.verticalCenter
            width: parent.width - detailIcon.width - parent.spacing
            text: detail.row.name
            wrapMode: Text.Wrap
            font.pixelSize: Style.font.heading
            font.bold: true
          }
        }
        Label {
          width: parent.width
          visible: text !== ""
          text: detail.row.description
          wrapMode: Text.Wrap
          lineHeight: 1.2
        }
        Column {
          width: parent.width
          spacing: Style.spacing.sm
          visible: detail.row.features.length > 0
          Repeater {
            model: detail.row.features
            Row {
              id: feature
              required property string modelData
              width: parent.width
              spacing: Style.spacing.lg
              Label { id: bullet; text: "•"; color: root.dim }
              Label { width: parent.width - bullet.width - parent.spacing; text: feature.modelData; color: root.dim; wrapMode: Text.Wrap }
            }
          }
        }
        Column {
          width: parent.width
          spacing: Style.spacing.sm
          visible: detail.row.shortcuts.length > 0
          PanelSectionHeader { foreground: root.ink; text: root.strings.t("shortcuts") }
          Repeater {
            model: detail.row.shortcuts
            Column {
              id: shortcut
              required property var modelData
              width: parent.width
              spacing: Style.spacing.xs
              Keycaps { width: parent.width; chords: shortcut.modelData.keys; orText: root.strings.t("or"); ink: root.ink }
              Label { visible: text !== ""; width: parent.width; text: shortcut.modelData.label; color: root.dim; font.pixelSize: Style.font.bodySmall; wrapMode: Text.Wrap }
            }
          }
        }
        Column {
          width: parent.width
          spacing: Style.spacing.sm
          visible: detail.row.command !== ""
          PanelSectionHeader { foreground: root.ink; text: root.strings.t("command") }
          Label { width: parent.width; text: detail.row.command; wrapMode: Text.Wrap }
        }
      }
    }

    Row {
      id: actions
      anchors { left: parent.left; bottom: parent.bottom }
      spacing: Style.spacing.controlGap
      Button {
        height: starButton.implicitHeight
        visible: root.canOpen
        bordered: true
        selected: true
        foreground: root.ink
        text: root.openText(detail.row)
        onClicked: root.openSelected()
      }
      Label {
        visible: !detail.row.available
        anchors.verticalCenter: parent.verticalCenter
        text: root.strings.t("missing")
        color: root.dim
      }
      Button {
        id: starButton
        visible: detail.row.available
        bordered: true
        foreground: root.ink
        iconText: detail.starred ? "󰓎" : "󰓒"
        text: root.strings.t(detail.starred ? "unstar" : "star")
        onClicked: root.starSelected()
      }
    }
  }

  Label {
    id: hint
    anchors { left: parent.left; bottom: parent.bottom }
    width: parent.width
    horizontalAlignment: Text.AlignHCenter
    text: root.strings.t(root.cards ? "hintCards" : "hintList")
    color: root.dim
    font.pixelSize: Style.font.caption
    elide: Text.ElideRight
  }
}
