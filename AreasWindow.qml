import Quickshell
import Quickshell.Wayland
import QtQuick
import QtQuick.Effects
import qs.Commons as Commons

// Workspace overview, opened by the dock's single workspace button
// (WorkspaceButton) or Super + Tab: a wide plate near the top. On top, what
// is typed to filter; under it one band per workspace of this monitor
// (AreaBand): its colour, name and what goes on there on the left, its
// windows as live thumbnails in a row (AreaThumb); last, a thin band for a
// new workspace. Up/Down (Tab, Super + Tab again) go from band to band,
// Left/Right along a band's windows, Enter goes, F2 names, F3 or a click on
// the number colours, Ctrl + Up/Down moves the workspace, Esc leaves. A
// thumbnail dragged onto another band moves the window there. Opened by a
// window being dragged (dock.areasDrop) it takes no input: each band is
// just a place to drop the window.
PanelWindow {
  id: areasWin
  required property var dock
  screen: dock.dockScreen
  visible: dock.areasOpen
  anchors { top: true; bottom: true; left: true; right: true }
  color: "transparent"
  WlrLayershell.namespace: "hugorolimf-dock-areas"
  WlrLayershell.layer: WlrLayer.Overlay
  WlrLayershell.keyboardFocus: dock.areasDrop ? WlrKeyboardFocus.None : WlrKeyboardFocus.Exclusive
  exclusionMode: ExclusionMode.Ignore
  readonly property Region noInput: Region {}
  mask: dock.areasDrop ? noInput : null
  // No glass behind it: the panel is opaque, so nothing shows past its
  // rounded corners.
  BackgroundEffect.blurRegion: Region {}

  Item {
    id: view
    anchors.fill: parent
    focus: true

    readonly property var dock: areasWin.dock
    readonly property color ink: Commons.Color.menu.text
    readonly property color paper: Commons.Color.menu.background
    // The look: one typeface (Onest, shipped in fonts/), corners of 10, 16
    // and pill, colour only for state.
    FontLoader { id: onest; source: Qt.resolvedUrl("fonts/Onest.ttf") }
    readonly property string face: onest.status === FontLoader.Ready ? onest.name : "Inter Variable"
    readonly property int head: 70

    // This monitor's workspaces as plain data, replaced only when something
    // really changed: [{ id, key, label, given, wins: [{ address, appId,
    // title, working }] (most recent first), minCount }].
    property var areas: []
    property string areasSign: ""
    function refresh() {
      if (!dock.areasOpen) return
      var out = []
      for (var i = 0; i < dock.wsModel.count; i++) {
        var key = dock.wsModel.get(i).key, ws = dock.wsMap[key]
        if (!ws || dock.wsClosing[key] !== undefined) continue
        var wins = dock.areaWindows(Number(key)).reverse().map(function(w) {
          var m = dock.aiMoveFor(w.address), to = m ? dock.wsMap[String(m.to)] : null
          return { address: w.address, appId: w.appId, title: w.title, working: !!w.working, minimized: !!w.minimized,
                   move: m && to && m.to !== Number(key) ? { to: m.to, toName: dock.areaNames[String(m.to)] || dock.aiName(m.to) || dock.tr("Área ") + to.name, why: m.why } : null }
        })
        out.push({ id: Number(key), key: key, label: ws.name, num: (ws.name.length < 2 ? "0" : "") + ws.name, given: dock.areaNames[key] || "", auto: dock.aiName(Number(key)), summary: dock.aiSummary(Number(key)),
                   ownTint: dock.areaColors[key] || "", tint: dock.areaTint(Number(key)), wins: wins, minCount: (ws.minApps || []).length })
      }
      // Minimized windows no workspace claims: a group of their own, last.
      var loose = dock.looseMinimized().map(function(w) {
        return { address: w.address, appId: w.appId, title: w.title, working: false, minimized: true, move: null }
      })
      if (loose.length > 0)
        out.push({ id: -1, key: "min", label: "", num: "↓", loose: true, given: dock.tr("Minimizadas"), auto: "", summary: "",
                   ownTint: "", tint: "", wins: loose, minCount: loose.length })
      var sign = JSON.stringify(out)
      if (sign === areasSign) return
      areasSign = sign
      areas = out
    }
    Connections {
      target: view.dock
      function onWsMapChanged() { view.refresh() }
      function onAreasTickChanged() { view.refresh() }
      function onAreaNamesChanged() { view.refresh() }
      function onAreaColorsChanged() { view.refresh() }
      function onAiAreasChanged() { view.refresh() }
      function onAiMovesChanged() { view.refresh() }
      function onAreasShownChanged() {
        if (!view.dock.areasShown) return
        view.editKey = ""
        view.dragWin = null
        view.pickKey = ""
        view.query = ""
        view.refresh()
        flick.contentY = 0
        view.selA = view.currentIndex()
        view.selW = -1
        view.forceActiveFocus()
      }
    }
    function nameOf(a) { return a.given || a.auto || dock.tr("Área ") + a.label }

    readonly property int bandH: 168
    readonly property int newH: 52
    readonly property int leftW: 256
    readonly property bool hasNew: dock.newWsId > 0
    property string query: ""
    // Every band, top to bottom, with where it sits: { kind: "area" | "new",
    // area, wins, y, h }. Typing keeps the windows whose title or app has
    // the words (all of a workspace whose name has).
    readonly property var bands: {
      var out = [], y = 0, q = query.toLowerCase()
      function has(t) { return String(t || "").toLowerCase().indexOf(q) >= 0 }
      for (var i = 0; i < areas.length; i++) {
        var a = areas[i], wins = a.wins
        if (q !== "" && !has(nameOf(a))) {
          wins = wins.filter(function(w) { return has(w.title) || has(view.dock.appLabel(w.appId)) })
          if (wins.length === 0) continue
        }
        out.push({ kind: "area", area: a, wins: wins, y: y, h: bandH })
        y += bandH
      }
      if (q === "" && hasNew) out.push({ kind: "new", wins: [], y: y, h: newH })
      return out
    }
    readonly property real listH: bands.length > 0 ? bands[bands.length - 1].y + bands[bands.length - 1].h + 10 : 64

    // The band the keyboard is on and, in it, the window (-1: the band
    // itself); the workspace being named (its key) and the one whose
    // colours are out.
    property int selA: 0
    property int selW: -1
    property string editKey: ""
    property string pickKey: ""
    readonly property var selBand: bands[selA] || null
    readonly property var selArea: selBand && selBand.area && !selBand.area.loose ? selBand.area : null
    onBandsChanged: {
      if (selA > bands.length - 1) selA = Math.max(0, bands.length - 1)
      if (selBand && selW > selBand.wins.length - 1) selW = selBand.wins.length - 1
    }
    onQueryChanged: { selA = 0; selW = query !== "" && bands[0] && bands[0].wins.length > 0 ? 0 : -1 }
    onSelAChanged: reveal()
    // Keeps the picked band in sight (and the list inside its bounds, also
    // while the plate is still growing to its size).
    function reveal() {
      var r = selBand, most = Math.max(0, listH - flick.height), to = flick.contentY
      if (r && r.y < to) to = r.y
      else if (r && r.y + r.h > to + flick.height) to = r.y + r.h + 10 - flick.height
      flick.contentY = Math.max(0, Math.min(most, to))
    }
    function currentIndex() {
      for (var i = 0; i < bands.length; i++) if (bands[i].area && bands[i].area.id === dock.currentWs) return i
      return 0
    }
    function openWin(w) {
      dock.closeAreas()
      if (w.minimized) dock.restoreAddress(w.address); else dock.raise(w.address)
    }
    function openSel() {
      var b = selBand
      if (!b) return
      if (b.kind === "new") dock.goArea(dock.newWsId)
      else if (selW >= 0 && b.wins[selW]) openWin(b.wins[selW])
      else if (!b.area.loose) dock.goArea(b.area.id)
    }
    // On to the next band (also Super + Tab pressed again: DockAreas).
    function step(delta) {
      if (editKey !== "" || bands.length === 0) return
      selA = (selA + delta + bands.length) % bands.length
      selW = query !== "" && selBand.wins.length > 0 ? 0 : -1
    }
    function side(delta) {
      if (selBand) selW = Math.max(-1, Math.min(selBand.wins.length - 1, selW + delta))
    }
    // The picked workspace trades places with its neighbour.
    function move(delta) {
      var to = selA + delta
      if (query !== "" || !selArea || !bands[to] || !bands[to].area || bands[to].area.loose) return
      dock.swapAreas(selArea.id, bands[to].area.id)
      selA = to
    }
    // A thumbnail being dragged: the window, the workspace it is on, where
    // the pointer is in the list, and the band under it.
    property var dragWin: null
    property int dragFrom: 0
    property real dragX: 0
    property real dragY: 0
    readonly property int dropBand: {
      if (dragWin === null) return -1
      for (var i = 0; i < bands.length; i++)
        if (dragY >= bands[i].y && dragY < bands[i].y + bands[i].h) return bands[i].area && bands[i].area.loose ? -1 : i
      return -1
    }
    function drop() {
      var b = bands[dropBand], w = dragWin
      dragWin = null
      if (!b || !w) return
      var to = b.kind === "new" ? dock.newWsId : b.area.id
      if (to > 0 && to !== dragFrom) dock.aiMove(w.address, to)
    }
    // Where each band is on the screen (WindowDrop needs it).
    function cardRects() {
      var out = [], oy = panel.y + flick.y - flick.contentY
      for (var i = 0; i < bands.length; i++) {
        var b = bands[i]
        if (b.area && b.area.loose) continue
        out.push({ id: b.kind === "new" ? dock.newWsId : b.area.id, x: panel.x + 8, y: oy + b.y, w: panel.width - 16, h: b.h, big: true })
      }
      return out
    }
    Component.onCompleted: dock.areasView = view

    Keys.onPressed: function(event) {
      if (editKey !== "") return
      var ctrl = event.modifiers & Qt.ControlModifier
      var plain = !(event.modifiers & (Qt.ControlModifier | Qt.AltModifier | Qt.MetaModifier))
      var enter = event.key === Qt.Key_Return || event.key === Qt.Key_Enter
      if (event.key === Qt.Key_Escape) { if (pickKey !== "") pickKey = ""; else if (query !== "") query = ""; else dock.closeAreas() }
      else if (ctrl && event.key === Qt.Key_Up) move(-1)
      else if (ctrl && event.key === Qt.Key_Down) move(1)
      else if (event.key === Qt.Key_Up || event.key === Qt.Key_Backtab) step(-1)
      else if (event.key === Qt.Key_Down || event.key === Qt.Key_Tab) step(1)
      else if (event.key === Qt.Key_Left) side(-1)
      else if (event.key === Qt.Key_Right) side(1)
      else if (enter) openSel()
      else if (event.key === Qt.Key_F2 && selArea) editKey = selArea.key
      else if (event.key === Qt.Key_F3 && selArea) dock.cycleAreaColor(selArea.id)
      else if (event.key === Qt.Key_Backspace && query !== "") query = query.slice(0, -1)
      else if (query === "" && plain && event.key >= Qt.Key_0 && event.key <= Qt.Key_9) {
        var n = event.key - Qt.Key_0
        dock.goArea(dock.wsBase + (n === 0 ? 10 : n))
      }
      else if (plain && event.text.length === 1 && (event.text > " " || (event.text === " " && query !== ""))) query += event.text
      else return
      event.accepted = true
    }

    Rectangle {
      anchors.fill: parent
      color: "black"
      opacity: view.dock.areasShown && !view.dock.areasDrop ? 0.22 : 0
      Behavior on opacity { NumberAnimation { duration: 180 } }
    }
    MouseArea { anchors.fill: parent; onClicked: view.dock.closeAreas() }

    Item {
      id: panel
      width: Math.min(1180, view.width - 120)
      height: Math.min(view.height - 160, view.head + view.listH)
      x: Math.round((view.width - width) / 2)
      // In the middle of the screen, like the Alt+Tab plate.
      y: Math.round((view.height - height) / 2)
      // In and out: p runs 0 (hidden) to 1 (in place).
      property real p: view.dock.areasShown ? 1 : 0
      Behavior on p { NumberAnimation { duration: view.dock.areasShown ? 200 : 140; easing.type: Easing.OutCubic } }
      opacity: p
      transform: Scale {
        origin.x: panel.width / 2
        origin.y: panel.height / 2
        xScale: 0.97 + 0.03 * panel.p
        yScale: xScale
      }

      Rectangle {
        anchors.fill: parent
        radius: 16
        antialiasing: true
        color: view.paper
        layer.enabled: true
        layer.effect: MultiEffect {
          shadowEnabled: true
          shadowColor: "black"
          shadowOpacity: 0.3
          shadowBlur: 1.0
          shadowVerticalOffset: 10
        }
      }
      MouseArea { anchors.fill: parent; onClicked: view.pickKey = "" }

      // What is typed; on the right, Claude on or off (a click).
      Rectangle { x: 12; y: 12; width: parent.width - 24; height: 44; radius: 10; color: Qt.rgba(view.ink.r, view.ink.g, view.ink.b, 0.06) }
      Text {
        textFormat: Text.PlainText
        x: 28; y: 12; height: 44
        verticalAlignment: Text.AlignVCenter
        text: "\uf002"
        color: view.ink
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
        text: view.query !== "" ? view.query : view.dock.tr("Buscar")
        color: view.ink
        opacity: view.query !== "" ? 1 : 0.4
        font.family: view.face
        font.pixelSize: 16
      }
      Text {
        textFormat: Text.PlainText
        anchors.right: parent.right
        anchors.rightMargin: 28
        y: 12; height: 44
        verticalAlignment: Text.AlignVCenter
        text: "✦"
        color: view.dock.smart ? "#6b9bff" : view.ink
        opacity: view.dock.smart ? 1 : 0.3
        font.pixelSize: 16
        SequentialAnimation on opacity {
          running: view.dock.smart && view.dock.aiBusy && view.dock.areasShown
          loops: Animation.Infinite
          alwaysRunToEnd: true
          NumberAnimation { to: 0.35; duration: 600 }
          NumberAnimation { to: 1; duration: 600 }
        }
        MouseArea { anchors.fill: parent; anchors.margins: -8; onClicked: view.dock.cfg.areasSmart = !view.dock.cfg.areasSmart }
      }

      Flickable {
        id: flick
        y: view.head
        width: parent.width
        height: parent.height - view.head
        contentHeight: view.listH
        onHeightChanged: view.reveal()
        clip: true
        interactive: view.dragWin === null
        boundsBehavior: Flickable.StopAtBounds
        Behavior on contentY { NumberAnimation { duration: 120; easing.type: Easing.OutCubic } }
        Repeater {
          model: view.bands
          AreaBand {
            required property var modelData
            required property int index
            view: panel.parent
            dock: areasWin.dock
            info: modelData
            row: index
          }
        }
        // What is being dragged, under the pointer.
        Rectangle {
          visible: view.dragWin !== null
          x: Math.min(flick.width - width - 8, view.dragX + 14)
          y: view.dragY - height / 2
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
            text: view.dragWin ? (view.dragWin.title || view.dock.appLabel(view.dragWin.appId)) : ""
            color: view.paper
            font.family: view.face
            font.pixelSize: 13
            font.weight: Font.Medium
          }
        }
        Text {
          textFormat: Text.PlainText
          visible: view.bands.length === 0
          anchors.horizontalCenter: parent.horizontalCenter
          y: 22
          text: view.dock.tr("Nada encontrado")
          color: view.ink
          opacity: 0.45
          font.family: view.face
          font.pixelSize: 14
        }
      }
    }
  }
}
