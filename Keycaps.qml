import QtQuick
import qs.Commons
import qs.Commons as Commons

// Shortcuts drawn as keys: [Super] + [F]  or  [Super] + [E]
Flow {
  id: root
  property var chords: []
  property string orText: ""
  property color ink
  spacing: Style.spacing.sm

  readonly property var parts: {
    var out = []
    root.chords.forEach(function(chord, i) {
      if (i > 0) out.push({ text: root.orText, key: false })
      chord.split(" + ").forEach(function(key, j) {
        if (j > 0) out.push({ text: "+", key: false })
        out.push({ text: key, key: true })
      })
    })
    return out
  }

  Repeater {
    model: root.parts
    Item {
      id: part
      required property var modelData
      width: modelData.key ? Math.max(height, label.implicitWidth + Style.spacing.md * 2) : label.implicitWidth
      height: Style.space(20)

      // The lower edge shows below the face, so it looks like a key.
      Rectangle {
        anchors.fill: parent
        visible: part.modelData.key
        radius: Style.space(4)
        color: Util.alpha(root.ink, 0.35)
        Rectangle {
          anchors { fill: parent; margins: 1; bottomMargin: Style.space(2) + 1 }
          radius: Style.space(3)
          color: Commons.Color.popups.background
          Rectangle { anchors.fill: parent; radius: parent.radius; color: Util.alpha(root.ink, 0.12) }
        }
      }
      Text {
        id: label
        anchors { centerIn: parent; verticalCenterOffset: part.modelData.key ? -1 : 0 }
        textFormat: Text.PlainText
        text: part.modelData.text
        color: part.modelData.key ? root.ink : Util.alpha(root.ink, 0.65)
        font.family: Style.font.family
        font.pixelSize: Style.font.caption
        font.bold: part.modelData.key
      }
    }
  }
}
