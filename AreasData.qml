import QtQuick

// This monitor's workspaces as plain data for the workspace overview
// (AreasWindow): [{ id, key, label, given, wins: [{ address, appId, title,
// working, minimized, move }] (most recent first), minCount }], then the
// minimized windows no workspace claims as a group of their own, last.
QtObject {
  required property var dock
  function build() {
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
    var loose = dock.looseMinimized().map(function(w) {
      return { address: w.address, appId: w.appId, title: w.title, working: false, minimized: true, move: null }
    })
    if (loose.length > 0)
      out.push({ id: -1, key: "min", label: "", num: "↓", loose: true, given: dock.tr("Minimizadas"), auto: "", summary: "",
                 ownTint: "", tint: "", wins: loose, minCount: loose.length })
    return out
  }
}
