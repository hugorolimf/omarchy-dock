import QtQuick
import qs.Commons as Commons

// What is being dragged in the workspace overview (AreasWindow), under the
// pointer.
Rectangle {
  id: ghostPlate
  required property var overview
  required property real maxX
  visible: overview.dragWin !== null
  x: Math.min(maxX - width - 8, overview.dragX + 14)
  y: overview.dragY - height / 2
  z: 5
  width: Math.min(260, ghost.implicitWidth + 24)
  height: 30
  radius: 10
  color: Commons.Color.accent
  Text {
    id: ghost
    textFormat: Text.PlainText
    anchors.centerIn: parent
    width: Math.min(implicitWidth, 236)
    elide: Text.ElideRight
    text: ghostPlate.overview.dragWin ? (ghostPlate.overview.dragWin.title || ghostPlate.overview.dock.appLabel(ghostPlate.overview.dragWin.appId)) : ""
    color: ghostPlate.overview.paper
    font.family: ghostPlate.overview.face
    font.pixelSize: 13
    font.weight: Font.Medium
  }
}
