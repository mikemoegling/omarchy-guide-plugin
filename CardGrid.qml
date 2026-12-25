import QtQuick
import qs.Commons
import qs.Ui
import "Model.js" as Model

// Every entry as a card, in as many columns as fit, under section headings.
// Each line of cards is one list row, so only the cards on show are built.
ListView {
  id: root

  required property var panel
  property var rows: []
  property string title: ""
  property bool showTips: false

  readonly property color ink: panel.ink
  readonly property color dim: panel.dim
  readonly property real gap: Style.spacing.xxl
  readonly property int columns: Math.max(1, Math.floor((width + gap) / (Style.space(270) + gap)))
  readonly property real cardWidth: Math.floor((width - gap * (columns - 1)) / columns)
  readonly property var lines: Model.cardLines(rows, columns, title)

  model: lines
  clip: true
  boundsBehavior: Flickable.StopAtBounds
  cacheBuffer: Style.space(600)
  WheelScroll { flickable: root }

  function reveal(index) {
    var line = Model.lineOf(lines, index)
    if (line < 0) return
    forceLayout()
    positionViewAtIndex(line, line === 0 ? ListView.Beginning : ListView.Contain)
  }

  function beside(index, step) { return Model.cardBeside(lines, index, step) }

  // Where a card's top edge is on screen, or null when it isn't built.
  function topOf(index) {
    var item = itemAtIndex(Model.lineOf(lines, index))
    return item ? item.y + item.cardsTop - contentY : null
  }

  // Scroll so the card's top edge is there again.
  function holdAt(index, top) {
    reveal(index)
    var now = topOf(index)
    if (top === null || now === null) return
    var bottom = originY + Math.max(0, contentHeight - height)
    contentY = Math.max(originY, Math.min(bottom, contentY + now - top))
  }

  component Label: Text {
    textFormat: Text.PlainText
    color: root.ink
    font.family: Style.font.family
    font.pixelSize: Style.font.body
  }

  component Heading: Column {
    id: heading
    property string text: ""
    property string intro: ""
    property string count: ""
    spacing: Style.spacing.xxs
    Row {
      spacing: Style.spacing.lg
      Label { id: headingText; text: heading.text; font.pixelSize: Style.font.heading; font.bold: true }
      Label { anchors.baseline: headingText.baseline; text: heading.count; color: root.dim }
    }
    Label { width: heading.width; text: heading.intro; color: root.dim; wrapMode: Text.Wrap }
  }

  delegate: Item {
    id: line
    required property int index
    required property var modelData
    readonly property bool headed: modelData.heading !== ""
    readonly property real cardsTop: headed ? heading.y + heading.height + Style.spacing.xl : 0
    property real tallest: 0
    width: root.width
    height: cardsTop + tallest + root.gap

    // Cards on a line share the height of the tallest.
    function measure() {
      var most = 0
      for (var i = 0; i < cards.count; i++) {
        var card = cards.itemAt(i)
        if (card) most = Math.max(most, card.implicitHeight)
      }
      tallest = most
    }

    Heading {
      id: heading
      visible: line.headed
      y: line.index === 0 ? 0 : Style.space(16)
      width: parent.width
      text: line.headed ? root.panel.categoryTitle(line.modelData.heading) : ""
      intro: line.headed ? root.panel.strings.t("intro." + line.modelData.heading) : ""
      count: line.headed ? root.panel.formatCount(line.modelData.count) : ""
    }

    Row {
      y: line.cardsTop
      width: parent.width
      spacing: root.gap
      Repeater {
        id: cards
        model: line.modelData.cells
        onCountChanged: line.measure()
        AppCard {
          id: card
          required property var modelData
          row: modelData.row
          strings: root.panel.strings
          ink: root.ink
          width: root.cardWidth
          height: line.tallest
          iconSource: root.panel.iconSource(row.icon)
          glyph: root.panel.categoryGlyph(row.category)
          current: modelData.index === root.panel.selectedIndex
          starred: root.panel.guide.favorites.indexOf(row.id) >= 0
          openText: root.panel.openText(row)
          onImplicitHeightChanged: line.measure()
          Component.onCompleted: line.measure()
          onChosen: root.panel.selectedIndex = modelData.index
          onOpened: { root.panel.selectedIndex = modelData.index; root.panel.openSelected() }
          onStarToggled: { root.panel.selectedIndex = modelData.index; root.panel.starSelected() }
          onCopied: function(text) { root.panel.guide.copy(text) }
        }
      }
    }
  }

  footer: Item {
    id: tips
    readonly property bool shown: root.showTips && root.panel.guide.tips.length > 0
    visible: shown
    width: root.width
    height: shown ? tipsColumn.implicitHeight + Style.space(16) : 0

    Column {
      id: tipsColumn
      y: Style.space(16)
      width: parent.width
      spacing: Style.spacing.xl
      Heading { width: parent.width; text: root.panel.strings.t("tips"); intro: root.panel.strings.t("tipsIntro") }
      Rectangle {
        width: parent.width
        height: tipsFlow.implicitHeight + Style.space(14) * 2
        radius: Style.cornerRadius
        color: Util.alpha(root.ink, 0.05)
        border.width: 1
        border.color: Util.alpha(root.ink, 0.18)
        Grid {
          id: tipsFlow
          x: Style.space(14)
          y: Style.space(14)
          width: parent.width - x * 2
          columns: width > Style.space(620) ? 2 : 1
          columnSpacing: Style.space(28)
          rowSpacing: Style.spacing.lg
          Repeater {
            model: root.panel.guide.tips
            Item {
              id: tip
              required property var modelData
              width: Math.floor((tipsFlow.width - tipsFlow.columnSpacing * (tipsFlow.columns - 1)) / tipsFlow.columns)
              height: Math.max(tipLabel.implicitHeight, tipKeys.implicitHeight)
              Label {
                id: tipLabel
                anchors { left: parent.left; right: tipKeys.left; rightMargin: Style.spacing.lg; verticalCenter: parent.verticalCenter }
                text: tip.modelData.label
                wrapMode: Text.Wrap
              }
              Keycaps {
                id: tipKeys
                anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                chords: tip.modelData.keys
                ink: root.ink
              }
            }
          }
        }
      }
    }
  }
}
