import QtQuick
import qs.Commons
import qs.Commons as Commons
import qs.Ui

// One entry as a card: what it is, what it does, its keys, and its buttons.
Rectangle {
  id: root

  required property var row
  required property var strings
  property color ink
  property string iconSource: ""
  property string glyph: ""
  property bool current: false
  property bool starred: false
  property string openText: ""

  signal chosen()
  signal opened()
  signal starToggled()
  signal copied(string text)

  readonly property color dim: Util.alpha(ink, 0.65)
  readonly property real pad: Style.space(14)

  implicitHeight: body.implicitHeight + foot.height + pad * 2 + Style.spacing.xl
  radius: Math.max(Style.cornerRadius, 0)
  color: Util.alpha(ink, current ? 0.11 : hover.hovered ? 0.08 : 0.05)
  border.width: current ? Math.max(2, Style.space(2)) : 1
  border.color: current ? Commons.Color.accent : Util.alpha(ink, hover.hovered ? 0.35 : 0.18)
  Behavior on color { ColorAnimation { duration: Style.duration(60) } }

  component Label: Text {
    textFormat: Text.PlainText
    color: root.ink
    font.family: Style.font.family
    font.pixelSize: Style.font.body
  }

  HoverHandler { id: hover }
  MouseArea {
    anchors.fill: parent
    onClicked: root.chosen()
    onDoubleClicked: if (root.openText !== "") root.opened()
  }

  // A stripe for what's new in this release.
  Rectangle {
    visible: root.row.isNew
    anchors { left: parent.left; top: parent.top; bottom: parent.bottom }
    width: Style.space(3)
    radius: root.radius
    color: Commons.Color.accent
  }

  Column {
    id: body
    anchors { left: parent.left; right: parent.right; top: parent.top; margins: root.pad }
    spacing: Style.spacing.lg
    opacity: root.row.available ? 1 : 0.65

    Item {
      width: parent.width
      height: Math.max(icon.height, name.implicitHeight, star.height)

      EntryIcon {
        id: icon
        anchors { left: parent.left; verticalCenter: parent.verticalCenter }
        size: Style.space(28)
        source: root.iconSource
        glyph: root.glyph
        color: root.ink
      }
      Label {
        id: name
        anchors { left: icon.right; leftMargin: Style.spacing.xl; verticalCenter: parent.verticalCenter }
        width: Math.min(implicitWidth, (badge.visible ? parent.width - badge.width - Style.spacing.lg : parent.width)
          - icon.width - star.width - Style.spacing.xl - Style.spacing.sm)
        text: root.row.name
        wrapMode: Text.Wrap
        maximumLineCount: 2
        elide: Text.ElideRight
        font.pixelSize: Style.font.title
        font.bold: true
      }
      Rectangle {
        id: badge
        visible: root.row.isNew
        anchors { left: name.right; leftMargin: Style.spacing.lg; verticalCenter: parent.verticalCenter }
        width: badgeText.implicitWidth + Style.spacing.md * 2
        height: badgeText.implicitHeight + Style.spacing.xxs * 2
        radius: Style.space(3)
        color: "transparent"
        border.width: 1
        border.color: Commons.Color.accent
        Label {
          id: badgeText
          anchors.centerIn: parent
          text: root.strings.t("new")
          color: Commons.Color.accent
          font.pixelSize: Style.font.caption
          font.bold: true
        }
      }
      PanelActionButton {
        id: star
        visible: root.row.available
        anchors { right: parent.right; verticalCenter: parent.verticalCenter }
        iconText: root.starred ? "󰓎" : "󰓒"
        foreground: root.starred ? Commons.Color.accent : root.dim
        hoverColor: Commons.Color.accent
        tooltipText: root.strings.t(root.starred ? "unstar" : "star")
        onClicked: root.starToggled()
      }
    }

    Label {
      width: parent.width
      visible: text !== ""
      text: root.row.description
      wrapMode: Text.Wrap
      lineHeight: 1.2
    }
    Column {
      width: parent.width
      visible: root.row.features.length > 0
      spacing: Style.spacing.xs
      Repeater {
        model: root.row.features
        Row {
          id: feature
          required property string modelData
          width: parent.width
          spacing: Style.spacing.lg
          Label { id: bullet; text: "•"; color: root.dim; font.pixelSize: Style.font.bodySmall }
          Label {
            width: feature.width - bullet.width - feature.spacing
            text: feature.modelData
            color: root.dim
            font.pixelSize: Style.font.bodySmall
            wrapMode: Text.Wrap
            lineHeight: 1.15
          }
        }
      }
    }
    Repeater {
      model: root.row.shortcuts
      Column {
        id: shortcut
        required property var modelData
        width: body.width
        spacing: Style.spacing.xs
        Label {
          width: parent.width
          visible: text !== ""
          text: shortcut.modelData.label
          color: root.dim
          font.pixelSize: Style.font.caption
          wrapMode: Text.Wrap
        }
        Keycaps { width: parent.width; chords: shortcut.modelData.keys; orText: root.strings.t("or"); ink: root.ink }
      }
    }
  }

  Item {
    id: foot
    anchors { left: parent.left; right: parent.right; bottom: parent.bottom; margins: root.pad }
    height: Style.space(26)

    Rectangle {
      id: openButton
      visible: root.openText !== ""
      width: visible ? openLabel.implicitWidth + Style.spacing.xxl * 2 : 0
      height: parent.height
      radius: root.radius
      color: openMouse.containsMouse ? Qt.lighter(Commons.Color.accent, 1.12) : Commons.Color.accent
      scale: openMouse.pressed ? 0.97 : 1
      Behavior on scale { NumberAnimation { duration: Style.duration(120); easing.type: Easing.OutCubic } }
      Label {
        id: openLabel
        anchors.centerIn: parent
        text: root.openText
        // Whichever of the two reads best on the theme's accent.
        color: Util.luminance(Commons.Color.accent) > 0.18 ? "#101010" : "#ffffff"
        font.bold: true
      }
      MouseArea {
        id: openMouse
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: root.opened()
      }
    }
    Label {
      visible: !root.row.available
      anchors.verticalCenter: parent.verticalCenter
      width: parent.width
      text: root.strings.t("missing")
      color: root.dim
      font.pixelSize: Style.font.bodySmall
      elide: Text.ElideRight
    }
    Label {
      id: command
      property bool justCopied: false
      visible: root.row.available && root.row.command !== ""
      anchors {
        left: openButton.right; leftMargin: openButton.visible ? Style.spacing.xl : 0
        right: parent.right; verticalCenter: parent.verticalCenter
      }
      text: justCopied ? root.strings.t("copied") : root.row.command
      color: justCopied ? Commons.Color.accent : commandMouse.containsMouse ? root.ink : root.dim
      font.pixelSize: Style.font.bodySmall
      elide: Text.ElideRight
      Timer { id: copiedTimer; interval: 1400; onTriggered: command.justCopied = false }
      MouseArea {
        id: commandMouse
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: {
          root.copied(root.row.command)
          command.justCopied = true
          copiedTimer.restart()
        }
        PanelToolTip { visible: commandMouse.containsMouse; text: root.strings.t("copy"); fontFamily: Style.font.family }
      }
    }
  }
}
