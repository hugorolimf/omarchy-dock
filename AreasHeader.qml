import QtQuick

// Top of the workspace overview (AreasWindow): what is typed to filter
// and, on the right, Claude on or off (a click).
Item {
  id: head
  required property var overview
  height: 56

  Rectangle { x: 12; y: 12; width: parent.width - 24; height: 44; radius: 10; color: Qt.rgba(head.overview.ink.r, head.overview.ink.g, head.overview.ink.b, 0.06) }
  Text {
    textFormat: Text.PlainText
    x: 28; y: 12; height: 44
    verticalAlignment: Text.AlignVCenter
    text: "\uf002"
    color: head.overview.ink
    opacity: 0.4
    font.family: "JetBrainsMono Nerd Font"
    font.pixelSize: 14
  }
  Text {
    textFormat: Text.PlainText
    x: 54; y: 12
    width: parent.width - 54 - 56
    height: 44
    verticalAlignment: Text.AlignVCenter
    elide: Text.ElideRight
    text: head.overview.query !== "" ? head.overview.query : head.overview.dock.tr("Buscar")
    color: head.overview.ink
    opacity: head.overview.query !== "" ? 1 : 0.4
    font.family: head.overview.face
    font.pixelSize: 16
  }
  Text {
    textFormat: Text.PlainText
    anchors.right: parent.right
    anchors.rightMargin: 28
    y: 12; height: 44
    verticalAlignment: Text.AlignVCenter
    text: "✦"
    color: head.overview.dock.smart ? "#6b9bff" : head.overview.ink
    opacity: head.overview.dock.smart ? 1 : 0.3
    font.pixelSize: 16
    SequentialAnimation on opacity {
      running: head.overview.dock.smart && head.overview.dock.aiBusy && head.overview.dock.areasShown
      loops: Animation.Infinite
      alwaysRunToEnd: true
      NumberAnimation { to: 0.35; duration: 600 }
      NumberAnimation { to: 1; duration: 600 }
    }
    MouseArea { anchors.fill: parent; anchors.margins: -8; onClicked: head.overview.dock.cfg.areasSmart = !head.overview.dock.cfg.areasSmart }
  }
}
