import QtQuick
import qs.Commons as Commons

// One band of the workspace overview (AreasWindow): on the left the
// workspace's name, number (in its colour; a click picks the colour) and what Claude says goes on there
// (or the colours to pick from); on the right its windows as thumbnails in
// a row (AreaThumb), narrower when there are many. The thin last band is
// the one for a new workspace.
Item {
  id: band
  required property var view
  required property var dock
  // (Not "band": that is this item's id.)
  required property var info
  required property int row
  readonly property bool isNew: info.kind === "new"
  readonly property var area: info.area || null
  readonly property bool picked: view.selA === row && !dock.areasDrop
  readonly property bool current: !isNew && area.id === dock.currentWs
  readonly property bool naming: !isNew && view.editKey === area.key
  readonly property bool picking: !isNew && view.pickKey === area.key
  readonly property color ink: Commons.Color.menu.text
  readonly property int gap: 10
  readonly property int count: info.wins.length
  readonly property real tileW: count > 0 ? Math.max(64, Math.min(190, Math.floor((width - view.leftW - 14 - gap * (count - 1)) / count))) : 0
  x: 12
  y: info.y
  width: parent.width - 24
  height: info.h - 8

  // The band is a soft card: a faint surface, a wash of the workspace's
  // colour coming in from the left, a little stronger when picked, and a
  // bar of that colour on the workspace on screen.
  Rectangle {
    anchors.fill: parent
    radius: 10
    color: band.ink
    opacity: band.isNew ? (band.picked ? 0.07 : 0.025) : band.picked ? (band.view.selW < 0 ? 0.09 : 0.06) : 0.04
    Behavior on opacity { NumberAnimation { duration: 110 } }
  }
  Rectangle {
    visible: !band.isNew && band.area.tint !== ""
    width: band.view.leftW + 60
    height: parent.height
    radius: 10
    opacity: band.current ? 0.22 : band.picked ? 0.16 : 0.1
    Behavior on opacity { NumberAnimation { duration: 110 } }
    gradient: Gradient {
      orientation: Gradient.Horizontal
      GradientStop { position: 0; color: band.isNew || band.area.tint === "" ? "transparent" : band.area.tint }
      GradientStop { position: 1; color: "transparent" }
    }
  }
  Rectangle {
    visible: band.current
    x: 0
    y: 14
    width: 3
    height: parent.height - 28
    radius: 1.5
    color: !band.isNew && band.area.tint !== "" ? band.area.tint : Commons.Color.accent
  }
  // Where a window being dragged would land.
  Rectangle {
    anchors.fill: parent
    radius: 10
    color: "transparent"
    border.width: 1.5
    border.color: Commons.Color.accent
    visible: band.view.dragWin !== null && band.view.dropBand === band.row
  }
  MouseArea {
    anchors.fill: parent
    hoverEnabled: true
    onPositionChanged: { band.view.selA = band.row; band.view.selW = -1 }
    onClicked: { band.view.pickKey = ""; band.view.selA = band.row; band.view.selW = -1; band.view.openSel() }
  }

  // --- New workspace.
  Text {
    textFormat: Text.PlainText
    visible: band.isNew
    x: 18
    height: parent.height
    verticalAlignment: Text.AlignVCenter
    text: "+   " + band.dock.tr("Nova área")
    color: band.ink
    opacity: 0.5
    font.family: band.view.face
    font.pixelSize: 15
    font.weight: Font.DemiBold
  }

  // --- The workspace: dot, name, number; under them the summary.
  Text {
    id: name
    textFormat: Text.PlainText
    visible: !band.isNew && !band.naming
    x: 18
    y: 18
    width: Math.min(implicitWidth, band.view.leftW - 18 - 52)
    height: 24
    verticalAlignment: Text.AlignVCenter
    elide: Text.ElideRight
    text: band.isNew ? "" : band.view.nameOf(band.area)
    color: band.ink
    font.family: band.view.face
    font.pixelSize: 16
    font.weight: Font.DemiBold
    font.letterSpacing: -0.2
  }
  TextInput {
    visible: band.naming
    x: 18
    y: 18
    width: band.view.leftW - 18 - 52
    height: 24
    verticalAlignment: TextInput.AlignVCenter
    clip: true
    color: band.ink
    selectionColor: Commons.Color.accent
    font.family: band.view.face
    font.pixelSize: 15
    font.weight: Font.DemiBold
    onVisibleChanged: if (visible) { text = band.area.given || band.area.auto; forceActiveFocus(); selectAll() }
    function done(save) {
      if (save) band.dock.setAreaName(band.area.id, text.trim())
      band.view.editKey = ""
      band.view.forceActiveFocus()
    }
    onAccepted: done(true)
    Keys.onEscapePressed: done(false)
  }
  // Its number in a pill, in the workspace's colour: filled on the one on
  // screen, faint on the rest.
  Rectangle {
    visible: !band.isNew && !band.area.loose
    x: band.view.leftW - 46
    y: 19
    width: 32
    height: 22
    radius: 11
    readonly property string tint: band.isNew ? "" : band.area.tint
    color: tint !== "" ? Qt.alpha(tint, band.current ? 1 : 0.18)
      : band.current ? Commons.Color.accent : Qt.rgba(band.ink.r, band.ink.g, band.ink.b, 0.07)
    Text {
      textFormat: Text.PlainText
      anchors.centerIn: parent
      text: band.isNew ? "" : band.area.num
      color: band.current ? Commons.Color.menu.background : parent.tint !== "" ? parent.tint : band.ink
      opacity: band.current || parent.tint !== "" ? 1 : 0.55
      font.family: band.view.face
      font.pixelSize: 12
      font.weight: Font.DemiBold
      font.features: { "tnum": 1 }
    }
    // A click on it brings out the colours.
    MouseArea {
      anchors.fill: parent
      anchors.margins: -6
      onClicked: band.view.pickKey = band.picking ? "" : band.area.key
    }
  }
  Text {
    textFormat: Text.PlainText
    visible: !band.isNew && !band.picking
    x: 18
    y: 50
    width: band.view.leftW - 18 - 16
    height: parent.height - 50 - 14
    lineHeight: 1.25
    wrapMode: Text.WordWrap
    elide: Text.ElideRight
    maximumLineCount: 4
    text: band.isNew ? "" : band.area.summary !== "" ? band.area.summary
      : band.count === 0 ? band.dock.tr("Nada aberto") : ""
    color: band.ink
    opacity: 0.5
    font.family: band.view.face
    font.pixelSize: 13
  }
  // The colours, in the summary's place: the first is "no colour of mine"
  // (Claude's, when it is on).
  Flow {
    visible: band.picking
    x: 18
    y: 54
    width: band.view.leftW - 18 - 16
    spacing: 8
    Repeater {
      model: band.picking ? [""].concat(band.dock.areaPalette) : []
      Rectangle {
        required property string modelData
        width: 18
        height: 18
        radius: 9
        color: modelData !== "" ? modelData : "transparent"
        border.width: modelData === "" ? 1.5 : band.area.ownTint === modelData ? 2 : 0
        border.color: modelData === "" ? Qt.rgba(band.ink.r, band.ink.g, band.ink.b, 0.45) : band.ink
        MouseArea {
          anchors.fill: parent
          anchors.margins: -3
          onClicked: { band.dock.setAreaColor(band.area.id, parent.modelData); band.view.pickKey = "" }
        }
      }
    }
  }

  // --- Its windows.
  Repeater {
    model: band.count
    AreaThumb {
      required property int index
      view: band.view
      dock: band.dock
      owner: band
      win: band.info.wins[index]
      wi: index
      x: band.view.leftW + index * (band.tileW + band.gap)
      y: 8
      width: band.tileW
      height: band.height - 16
    }
  }
}
