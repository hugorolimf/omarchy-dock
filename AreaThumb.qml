import Quickshell.Hyprland
import Quickshell.Wayland
import QtQuick
import QtQuick.Effects
import qs.Commons as Commons

// One window in a band of the workspace overview (AreaBand): its live
// thumbnail, then its icon and title; a blue dot while Claude Code works in
// it, and a blue chip with the workspace Claude would move it to (a click
// on the chip moves it). Click opens; held and dragged onto another band it
// moves there.
Item {
  id: tile
  required property var view
  required property var dock
  required property var owner
  required property var win
  required property int wi
  readonly property bool picked: view.selA === owner.row && view.selW === wi && !dock.areasDrop
  // Live capture only for the tiles the overview allows (AreasLive: in
  // sight, not clipped, a dozen at most); the rest show the app's icon.
  readonly property bool live: !!view.liveWins[win.address]
  readonly property bool dragged: view.dragWin !== null && view.dragWin.address === win.address
  readonly property color ink: Commons.Color.menu.text
  readonly property var toplevel: {
    var list = Hyprland.toplevels.values || [], a = String(win.address).replace(/^0x/, "")
    for (var i = 0; i < list.length; i++) if (String(list[i].address || "").replace(/^0x/, "") === a) return list[i]
    return null
  }
  opacity: dragged ? 0.35 : 1
  // The picked one comes a little forward.
  scale: picked ? 1.03 : 1
  z: picked ? 2 : 0
  Behavior on scale { NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }

  Rectangle {
    anchors.fill: parent
    radius: 10
    color: tile.ink
    opacity: tile.picked ? 0.13 : 0
    Behavior on opacity { NumberAnimation { duration: 110 } }
  }
  Item {
    id: frame
    x: 5; y: 5
    width: parent.width - 10
    height: parent.height - 10 - 26
    opacity: tile.win.minimized ? 0.4 : 1
    Rectangle { anchors.fill: parent; radius: 6; color: Qt.rgba(tile.ink.r, tile.ink.g, tile.ink.b, 0.06) }
    Item {
      anchors.fill: parent
      layer.enabled: true
      layer.smooth: true
      layer.effect: MultiEffect {
        maskEnabled: true
        maskSource: frameMask
        maskThresholdMin: 0.5
        maskSpreadAtMin: 0.05
      }
      ScreencopyView {
        id: shot
        readonly property real aspect: sourceSize.height > 0 ? sourceSize.width / sourceSize.height : 16 / 10
        readonly property bool wide: aspect > frame.width / frame.height
        anchors.horizontalCenter: parent.horizontalCenter
        width: wide ? frame.height * aspect : frame.width
        height: wide ? frame.height : frame.width / aspect
        // Captured only while the overview is up and the tile is allowed.
        captureSource: tile.dock.areasShown && tile.live && tile.toplevel ? tile.toplevel.wayland : null
        live: true
        paintCursor: false
        // Never a buffer larger than 480 x 320, whatever the window's size.
        constraintSize: Qt.size(Math.min(480, Math.ceil(width * 2)), Math.min(320, Math.ceil(height * 2)))
        visible: hasContent && tile.live
      }
    }
    Item {
      id: frameMask
      anchors.fill: parent
      visible: false
      layer.enabled: true
      Rectangle { anchors.fill: parent; radius: 6; color: "white"; antialiasing: true }
    }
    // A hairline around the picture, so light windows don't melt into
    // the plate.
    Rectangle {
      anchors.fill: parent
      radius: 6
      color: "transparent"
      border.width: 1
      border.color: Qt.rgba(tile.ink.r, tile.ink.g, tile.ink.b, tile.picked ? 0.28 : 0.1)
    }
    Image {
      anchors.centerIn: parent
      visible: !shot.visible
      width: Math.min(parent.width, parent.height) * 0.42
      height: width
      sourceSize: Qt.size(width * 2, height * 2)
      source: tile.dock.iconFor(tile.dock.iconCandidates(tile.win.appId), 0)
      smooth: true
    }
  }
  Image {
    id: icon
    x: 7
    y: frame.y + frame.height + 6
    width: 16; height: 16
    sourceSize: Qt.size(32, 32)
    source: tile.dock.iconFor(tile.dock.iconCandidates(tile.win.appId), 0)
    opacity: tile.win.minimized ? 0.45 : 1
    smooth: true
  }
  Text {
    id: title
    textFormat: Text.PlainText
    x: 28
    y: icon.y - 1
    width: Math.min(implicitWidth, parent.width - 28 - (tile.win.working ? 18 : 6))
    height: 18
    verticalAlignment: Text.AlignVCenter
    elide: Text.ElideRight
    text: tile.win.title || tile.dock.appLabel(tile.win.appId)
    color: tile.ink
    opacity: tile.win.minimized ? 0.45 : tile.picked ? 1 : 0.8
    font.family: tile.view.face
    font.pixelSize: 12
    font.weight: tile.picked ? Font.DemiBold : Font.Normal
  }
  Rectangle {
    visible: tile.win.working
    x: title.x + title.width + 6
    y: title.y + 6
    width: 6; height: 6; radius: 3
    color: "#6b9bff"
  }

  // Click opens; held and dragged onto another band, it moves there.
  MouseArea {
    anchors.fill: parent
    hoverEnabled: true
    property real downX: 0
    property real downY: 0
    onPressed: function(mouse) { downX = mouse.x; downY = mouse.y }
    onPositionChanged: function(mouse) {
      if (!pressed) { tile.view.selA = tile.owner.row; tile.view.selW = tile.wi; return }
      if (tile.win.minimized) return
      if (tile.view.dragWin === null && Math.abs(mouse.x - downX) + Math.abs(mouse.y - downY) > 8) {
        tile.view.dragFrom = tile.owner.area.id
        tile.view.dragWin = tile.win
      }
      if (tile.view.dragWin !== null) {
        tile.view.dragX = tile.owner.x + tile.x + mouse.x
        tile.view.dragY = tile.owner.y + tile.y + mouse.y
      }
    }
    onReleased: if (tile.view.dragWin !== null) tile.view.drop()
    onCanceled: tile.view.dragWin = null
    onClicked: { tile.view.pickKey = ""; tile.view.openWin(tile.win) }
  }

  // Where Claude would move it.
  Rectangle {
    readonly property var move: tile.win.move
    visible: !!move
    x: frame.x + 4
    y: frame.y + 4
    width: Math.min(chip.implicitWidth + 14, frame.width - 8)
    height: 20
    radius: 10
    color: chipMouse.containsMouse ? "#86adff" : "#6b9bff"
    Text {
      id: chip
      textFormat: Text.PlainText
      anchors.centerIn: parent
      width: Math.min(implicitWidth, parent.width - 12)
      elide: Text.ElideRight
      text: parent.move ? "→ " + parent.move.toName : ""
      color: "#10131c"
      font.family: tile.view.face
      font.pixelSize: 11
      font.weight: Font.DemiBold
    }
    MouseArea {
      id: chipMouse
      anchors.fill: parent
      hoverEnabled: true
      onClicked: tile.dock.aiMove(tile.win.address, parent.move.to)
    }
  }
}
