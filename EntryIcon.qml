import QtQuick
import qs.Commons

// An app's own icon, or a glyph when it has none.
Item {
  id: root
  property real size: 20
  property string source: ""
  property string glyph: ""
  property color color
  width: size
  height: size

  Image {
    id: image
    anchors.fill: parent
    source: root.source
    sourceSize: Qt.size(Math.round(root.size * 2), Math.round(root.size * 2))
    fillMode: Image.PreserveAspectFit
    asynchronous: true
    visible: status === Image.Ready
  }
  Text {
    anchors.centerIn: parent
    visible: !image.visible
    textFormat: Text.PlainText
    text: root.glyph
    color: root.color
    font.family: Style.font.family
    font.pixelSize: Math.round(root.size * 0.85)
  }
}
