import QtQuick
import qs.Commons as Commons

// The workspaces as one button (instead of WorkspaceStrip's tile each): a
// small card per workspace, the current one lit, over the current one's
// number. Click opens the overview (AreasWindow), scroll steps through the
// workspaces; a window dragged onto it opens the overview to take it.
Item {
  id: btn
  required property var dock
  visible: dock.wsButton
  anchors.bottom: parent.bottom
  implicitWidth: dock.spacing + dock.tileWidth + dock.spacing
  implicitHeight: dock.baseSize

  readonly property color ink: Commons.Color.menu.text
  readonly property int iconSize: Math.round(dock.baseSize * 0.38)
  readonly property int numH: Math.max(9, Math.round(dock.baseSize * 0.2))
  readonly property int topY: Math.round(dock.baseSize * 0.43 - iconSize / 2)
  readonly property int numY: Math.round(dock.baseSize - 4.5 - numH / 2)
  readonly property var list: dock.workspaceList
  readonly property int shownCount: Math.max(1, Math.min(5, list.length))
  readonly property bool receiving: dock.windowDragging && !dock.areasOpen && dock.dropWs > 0 && dock.dropWs === dock.newWsId

  // Where the button is on the screen (WindowDrop needs it).
  function rect() {
    var w = dock.dockWindow
    if (!visible || !w || !dock.dockScreen) return null
    var p = tile.mapToItem(null, 0, 0)
    return { x: p.x, y: p.y + dock.dockScreen.height - w.height, w: tile.width, h: tile.height }
  }
  Component.onCompleted: dock.wsButtonItem = btn

  property bool wheelReady: true
  Timer { id: wheelGate; interval: 180; onTriggered: btn.wheelReady = true }
  WheelHandler {
    onWheel: function(event) {
      if (!btn.wheelReady || event.angleDelta.y === 0) return
      btn.wheelReady = false
      wheelGate.restart()
      btn.dock.stepWorkspace(event.angleDelta.y < 0 ? 1 : -1)
    }
  }

  Item {
    id: tile
    x: btn.dock.spacing
    width: btn.dock.tileWidth
    height: btn.dock.baseSize
    scale: btn.receiving ? 1.16 : 1
    transformOrigin: Item.Bottom
    Behavior on scale { NumberAnimation { duration: 200; easing.type: Easing.OutBack } }

    Rectangle {
      anchors.fill: parent
      anchors.margins: 1
      radius: Math.round(btn.dock.baseSize * 0.2)
      antialiasing: true
      color: btn.receiving ? Qt.rgba(Commons.Color.accent.r, Commons.Color.accent.g, Commons.Color.accent.b, 0.25)
        : Qt.rgba(btn.ink.r, btn.ink.g, btn.ink.b, btn.dock.areasShown ? 0.14 : mouse.containsMouse ? 0.08 : 0)
      border.width: btn.receiving ? 1.5 : 0
      border.color: Commons.Color.accent
      Behavior on color { ColorAnimation { duration: 160 } }
    }

    // One small card per workspace (five at most), the current one lit.
    Row {
      id: cards
      anchors.horizontalCenter: parent.horizontalCenter
      y: btn.topY
      height: btn.iconSize
      spacing: 2
      readonly property real cardW: Math.max(3, Math.min(Math.round(btn.iconSize * 0.42),
        (tile.width - 10 - spacing * (btn.shownCount - 1)) / btn.shownCount))
      // Past five, the window of cards shown keeps the current one in it.
      readonly property int first: {
        var cur = 0
        for (var i = 0; i < btn.list.length; i++) if (btn.list[i].id === btn.dock.currentWs) cur = i
        return Math.max(0, Math.min(btn.list.length - btn.shownCount, cur - Math.floor(btn.shownCount / 2)))
      }
      Repeater {
        model: btn.shownCount
        Rectangle {
          required property int index
          readonly property var ws: btn.list[cards.first + index] || null
          readonly property bool current: !!ws && ws.id === btn.dock.currentWs
          readonly property bool empty: !ws || (ws.apps.length === 0 && (ws.minApps || []).length === 0)
          anchors.verticalCenter: parent.verticalCenter
          width: cards.cardW
          height: Math.round(btn.iconSize * (current ? 0.78 : 0.62))
          radius: Math.max(1.5, width * 0.22)
          antialiasing: true
          // Neutral on purpose: the area colours belong to the overview only.
          color: Qt.rgba(btn.ink.r, btn.ink.g, btn.ink.b, current ? 0.95 : empty ? 0 : 0.4)
          border.width: empty && !current ? 1 : 0
          border.color: Qt.rgba(btn.ink.r, btn.ink.g, btn.ink.b, 0.4)
          Behavior on height { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
          Behavior on color { ColorAnimation { duration: 180 } }
        }
      }
    }

    Text {
      textFormat: Text.PlainText
      anchors.horizontalCenter: parent.horizontalCenter
      y: btn.numY
      height: btn.numH
      verticalAlignment: Text.AlignVCenter
      text: btn.dock.currentWs > 0 ? btn.dock.wsLabel(btn.dock.currentWs) : ""
      color: btn.ink
      font.family: "JetBrainsMono Nerd Font"
      font.pixelSize: btn.numH
      font.weight: Font.DemiBold
    }

    // Claude has a window to suggest moving: a small mark on the button.
    Rectangle {
      visible: btn.dock.smart && btn.dock.aiMoves.length > 0
      anchors.right: parent.right
      anchors.rightMargin: 3
      y: 3
      width: 7
      height: 7
      radius: 3.5
      color: "#6b9bff"
    }

    MouseArea {
      id: mouse
      anchors.fill: parent
      hoverEnabled: true
      onClicked: btn.dock.toggleAreas()
    }
  }
}
