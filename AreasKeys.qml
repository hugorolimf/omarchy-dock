import QtQuick

// The keyboard in the workspace overview (AreasWindow): Up/Down (Tab)
// from band to band, Ctrl + Up/Down moves the workspace, Left/Right along
// a band's windows, Enter goes, F2 names, F3 colours, digits go to a
// workspace, anything else typed filters, Esc steps back.
QtObject {
  required property var overview
  function handle(event) {
    var v = overview, dock = v.dock
    if (v.editKey !== "") return
    var ctrl = event.modifiers & Qt.ControlModifier
    var plain = !(event.modifiers & (Qt.ControlModifier | Qt.AltModifier | Qt.MetaModifier))
    var enter = event.key === Qt.Key_Return || event.key === Qt.Key_Enter
    if (event.key === Qt.Key_Escape) { if (v.pickKey !== "") v.pickKey = ""; else if (v.query !== "") v.query = ""; else dock.closeAreas() }
    else if (ctrl && event.key === Qt.Key_Up) v.move(-1)
    else if (ctrl && event.key === Qt.Key_Down) v.move(1)
    else if (event.key === Qt.Key_Up || event.key === Qt.Key_Backtab) v.step(-1)
    else if (event.key === Qt.Key_Down || event.key === Qt.Key_Tab) v.step(1)
    else if (event.key === Qt.Key_Left) v.side(-1)
    else if (event.key === Qt.Key_Right) v.side(1)
    else if (enter) v.openSel()
    else if (event.key === Qt.Key_F2 && v.selArea) v.editKey = v.selArea.key
    else if (event.key === Qt.Key_F3 && v.selArea) dock.cycleAreaColor(v.selArea.id)
    else if (event.key === Qt.Key_Backspace && v.query !== "") v.query = v.query.slice(0, -1)
    else if (v.query === "" && plain && event.key >= Qt.Key_0 && event.key <= Qt.Key_9) {
      var n = event.key - Qt.Key_0
      dock.goArea(dock.wsBase + (n === 0 ? 10 : n))
    }
    else if (plain && event.text.length === 1 && (event.text > " " || (event.text === " " && v.query !== ""))) v.query += event.text
    else return
    event.accepted = true
  }
}
