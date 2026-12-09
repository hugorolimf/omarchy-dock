import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import QtQuick

// Layer of the dock between DockAreas and DockPins (see DockCore): what
// makes the workspace overview smart. Without anything leaving the
// computer: when each workspace was last on screen. With "areasSmart" on
// (areas-ai.sh asks Claude's fast model about the window titles): a name, a
// one-line summary and a colour for each workspace the user hasn't named or
// coloured, and windows that seem to belong on another workspace
// (suggested, never moved by itself). It works on its own, in the
// background; nothing has to be asked. What it knows is also published
// (engine-<monitor>.json) so the Alt+Tab plugin shows the same names,
// colours and suggestions.
DockAreas {
  id: root

  readonly property bool smart: wsButton && cfg.areasSmart
  readonly property string aiScript: String(Qt.resolvedUrl("areas-ai.sh")).replace(/^[a-z]+:\/\//, "")
  readonly property string aiLang: Qt.locale().name.slice(0, 2)

  // --- When each workspace was last on screen: id -> ms, in
  // <stateDir>/area-seen.json.
  property var areaSeen: ({})
  property int seenWs: -1
  FileView {
    id: seenFile
    path: root.stateDir + "/area-seen.json"
    printErrors: false
    onLoaded: { try { root.areaSeen = JSON.parse(text()) || ({}) } catch (e) {} }
  }
  onCurrentWsChanged: {
    if (seenWs > 0 && seenWs !== currentWs) {
      var n = Object.assign({}, areaSeen)
      n[String(seenWs)] = Date.now()
      areaSeen = n
      seenFile.setText(JSON.stringify(n) + "\n")
    }
    seenWs = currentWs
  }
  // "now", "5 min", "2 h", "3 d", or "" when never seen leaving.
  function seenAgo(id) {
    if (id === currentWs) return tr("agora")
    var t = areaSeen[String(id)]
    if (!t) return ""
    var m = Math.max(1, Math.round((Date.now() - t) / 60000))
    return tr("há ") + (m < 60 ? m + " min" : m < 1440 ? Math.round(m / 60) + " h" : Math.round(m / 1440) + " d")
  }

  // --- Time on each workspace today, a minute at a time while this
  // monitor is the one in use: { day, ms: id -> ms }, in
  // <stateDir>/area-time.json. (A computer left on keeps counting.)
  property var areaTime: ({ day: "", ms: ({}) })
  property int timeTicks: 0
  FileView {
    id: timeFile
    path: root.stateDir + "/area-time.json"
    printErrors: false
    onLoaded: { try { var t = JSON.parse(text()); if (t && t.ms) root.areaTime = t } catch (e) {} }
  }
  Timer {
    interval: 60000
    running: true
    repeat: true
    onTriggered: {
      if (!(root.currentWs > 0) || (Hyprland.focusedMonitor && root.monitor && Hyprland.focusedMonitor !== root.monitor)) return
      var day = Qt.formatDate(new Date(), "yyyy-MM-dd")
      var ms = root.areaTime.day === day ? Object.assign({}, root.areaTime.ms) : ({})
      ms[String(root.currentWs)] = (ms[String(root.currentWs)] || 0) + 60000
      root.areaTime = { day: day, ms: ms }
      if (++root.timeTicks % 5 === 0) timeFile.setText(JSON.stringify(root.areaTime) + "\n")
    }
  }
  function minutesToday(id) {
    if (areaTime.day !== Qt.formatDate(new Date(), "yyyy-MM-dd")) return 0
    return Math.round((areaTime.ms[String(id)] || 0) / 60000)
  }
  // "35 min", "1 h 20", or "" under a minute.
  function timeToday(id) {
    var m = minutesToday(id)
    return m < 1 ? "" : m < 60 ? m + " min" : Math.floor(m / 60) + " h " + (m % 60 < 10 ? "0" : "") + (m % 60)
  }

  // --- Names, summaries, colours and moves from the model. aiAreas: id ->
  // { name, summary, color, sign }, kept in <stateDir>/areas-ai.json; an
  // answer stays for as long as the workspace holds the same windows (sign),
  // so names don't flicker as titles change; when the titles did change and the
  // answer is over 20 minutes old, it is asked again, so the summary keeps
  // up with the work. aiMoves: [{ address, to, why }].
  property var aiAreas: ({})
  property var aiMoves: []
  property bool aiBusy: false
  property var aiAsked: ({})
  FileView {
    id: aiFile
    path: root.stateDir + "/areas-ai.json"
    printErrors: false
    onLoaded: { try { root.aiAreas = JSON.parse(text()) || ({}) } catch (e) {} }
  }
  function aiName(id) { var a = smart ? aiAreas[String(id)] : null; return a && a.name ? String(a.name) : "" }
  function aiSummary(id) { var a = smart ? aiAreas[String(id)] : null; return a && a.summary ? String(a.summary) : "" }
  function aiColor(id) {
    var a = smart ? aiAreas[String(id)] : null
    return a && typeof a.color === "number" && areaPalette[a.color] ? areaPalette[a.color] : ""
  }
  // The colour a workspace shows: the user's, else Claude's, else (smart
  // on) one by its number, so every workspace has a colour from the start.
  function areaTint(id) {
    return areaColors[String(id)] || aiColor(id) || (smart && id > 0 ? areaPalette[((id - 1) % 10) % areaPalette.length] : "")
  }
  function aiMoveFor(address) {
    if (!smart) return null
    for (var i = 0; i < aiMoves.length; i++) if (bare(aiMoves[i].address) === bare(address)) return aiMoves[i]
    return null
  }
  // The overview opened: ask about the workspaces whose windows changed
  // since their last answer (all go in, for context; one call).
  // Limits on what goes to the model and what comes back.
  readonly property int aiMaxAreas: 20
  readonly property int aiMaxWins: 30
  readonly property int aiMaxTitle: 120
  readonly property int aiMaxBytes: 32768
  readonly property int aiMaxReply: 65536
  // Size in UTF-8 bytes (a lone surrogate, as a cut title can leave,
  // counts as the most it could be).
  function utf8Len(t) {
    try { return unescape(encodeURIComponent(String(t))).length } catch (e) { return String(t).length * 3 }
  }
  function aiRefresh() {
    if (!smart || aiBusy) return
    var areas = [], asked = ({}), stale = false
    for (var i = 0; i < workspaceList.length; i++) {
      var id = workspaceList[i].id, wins = areaWindows(id)
      if (wins.length === 0) continue
      var sign = wins.map(function(w) { return w.address }).sort().join(",")
      var titles = wins.map(function(w) { return w.title }).sort().join("|"), was = aiAreas[String(id)]
      asked[String(id)] = { sign: sign, titles: titles }
      if (!was || was.labels === undefined || was.sign !== sign || (was.titles !== titles && Date.now() - (was.at || 0) > 20 * 60000)) stale = true
      if (areas.length >= aiMaxAreas) continue
      areas.push({ id: id, name: String(areaNames[String(id)] || "").slice(0, 40), minutes: minutesToday(id), windows: wins.slice(0, aiMaxWins).map(function(w) {
        return { a: w.address, app: String(appLabel(w.appId) || "").slice(0, 40), title: String(w.title || "").slice(0, aiMaxTitle) } }) })
    }
    if (!stale || areas.length === 0) return
    // Never more than aiMaxBytes leave: the last workspaces are dropped
    // until the request fits.
    var input = JSON.stringify({ palette: areaPaletteNames, areas: areas })
    while (utf8Len(input) > aiMaxBytes && areas.length > 1) {
      areas.pop()
      input = JSON.stringify({ palette: areaPaletteNames, areas: areas })
    }
    if (utf8Len(input) > aiMaxBytes) return
    aiAsked = asked
    aiBusy = true
    aiProc.input = input
    aiProc.command = ["bash", aiScript, "areas", aiLang]
    aiProc.running = true
    aiGiveUp.restart()
  }
  // Backstop to the script's own timeout: an answer that never ends is cut.
  property Timer aiGiveUp: Timer { interval: 100000; onTriggered: aiProc.running = false }
  onAreasTickChanged: if (areasShown && !areasDrop) aiRefresh()

  // On its own, without the overview open: a while after windows come, go
  // or change workspace (and every few minutes, for titles that changed)
  // it reads the workspaces again and asks only if something is stale. So
  // names, colours, summaries and suggestions are there before anyone asks.
  property Timer aiSoon: Timer {
    interval: 45000
    onTriggered: { Hyprland.refreshToplevels(); root.aiLook.restart() }
  }
  property Timer aiLook: Timer { interval: 400; onTriggered: root.aiRefresh() }
  property Timer aiEvery: Timer {
    interval: 5 * 60000
    running: root.smart
    repeat: true
    onTriggered: { Hyprland.refreshToplevels(); root.aiLook.restart() }
  }
  onWorkspaceListChanged: {
    publishSoon.restart()
    if (smart && aiWindowsSign() !== aiSeenSign) { aiSeenSign = aiWindowsSign(); aiSoon.restart() }
  }
  onSmartChanged: if (smart) aiSoon.restart()
  property string aiSeenSign: ""
  function aiWindowsSign() { return workspaceList.map(function(w) { return w.id + ":" + w.apps.length }).join(",") }

  // --- The engine's output, for whoever else wants it (the Alt+Tab plugin
  // reads it): what this monitor's workspaces are called, their colour and
  // summary, and where Claude would move a window, in
  // <stateDir>/engine-<monitor>.json, rewritten a moment after any of it
  // changes. { areas: id -> { name, color, summary }, moves: address ->
  // { to, name }, labels: address -> Claude's short name for the window }.
  property Timer publishSoon: Timer { interval: 300; onTriggered: root.publish() }
  onAreaNamesChanged: publishSoon.restart()
  onAreaColorsChanged: publishSoon.restart()
  onAiAreasChanged: publishSoon.restart()
  onAiMovesChanged: publishSoon.restart()
  onDockScreenChanged: publishSoon.restart()
  Component.onCompleted: publishSoon.restart()
  function bare(a) { return String(a).replace(/^0x/, "") }
  function areaTitle(id) { return areaNames[String(id)] || aiName(id) }
  function publish() {
    if (!dockScreen) return
    var areas = ({}), moves = ({}), labels = ({}), related = []
    for (var i = 0; i < workspaceList.length; i++) {
      var id = workspaceList[i].id, k = String(id), ai = smart ? aiAreas[k] : null
      areas[k] = { name: areaTitle(id), color: areaTint(id), summary: aiSummary(id) }
      if (ai && ai.labels) for (var a in ai.labels) labels[bare(a)] = ai.labels[a]
      if (ai && ai.related && ai.related.length > 0) related.push(k + " " + ai.related.map(bare).join(" "))
    }
    for (var m = 0; smart && m < aiMoves.length; m++) {
      var mv = aiMoves[m]
      moves[bare(mv.address)] = { to: mv.to, name: areaTitle(mv.to) || tr("Área ") + wsLabel(mv.to) }
    }
    var text = JSON.stringify({ areas: areas, moves: moves, labels: labels }) + "\n" + related.join("|")
    if (text === published) return
    published = text
    // The JSON for QML readers; next to it, for Hyprland's Lua (no JSON
    // there), related-<monitor>: a line per workspace, "id address…".
    Quickshell.execDetached(["sh", "-c", 'mkdir -p "$(dirname "$1")" && printf "%s\n" "$2" > "$1.tmp" && mv "$1.tmp" "$1" && printf "%s\n" "$4" > "$3.tmp" && mv "$3.tmp" "$3"',
      "sh", stateDir + "/engine-" + dockScreen.name + ".json", JSON.stringify({ areas: areas, moves: moves, labels: labels }),
      stateDir + "/related-" + dockScreen.name, related.join("\n")])
  }
  property string published: ""
  function aiJson(text) {
    var t = String(text || ""), i = t.indexOf("{"), j = t.lastIndexOf("}")
    if (i < 0 || j <= i) return null
    try { return JSON.parse(t.slice(i, j + 1)) } catch (e) { return null }
  }
  Process {
    id: aiProc
    property string input: ""
    stdinEnabled: true
    onStarted: { write(input); stdinEnabled = false }
    stdout: StdioCollector {
      onStreamFinished: {
        // The script stops reading past aiMaxReply bytes; anything that
        // long is not a valid answer.
        if (root.utf8Len(text) > root.aiMaxReply) return
        var r = root.aiJson(text), next = Object.assign({}, root.aiAreas)
        if (r && r.areas) {
          for (var id in root.aiAsked) {
            var a = r.areas[id]
            if (!a) continue
            var labels = ({}), mine = root.aiAsked[id].sign.split(",")
            for (var w = 0; w < mine.length; w++)
              if (r.labels && r.labels[mine[w]]) labels[root.addr(mine[w])] = String(r.labels[mine[w]]).slice(0, 48)
            next[id] = { name: String(a.name || "").slice(0, 40), summary: String(a.summary || "").slice(0, 120),
                         color: typeof a.color === "number" ? a.color : -1, labels: labels,
                         related: (a.related || []).slice(0, 3).map(function(x) { return root.addr(String(x)) }),
                         sign: root.aiAsked[id].sign, titles: root.aiAsked[id].titles, at: Date.now() }
          }
          root.aiAreas = next
          aiFile.setText(JSON.stringify(next) + "\n")
          root.aiMoves = (r.moves || []).filter(function(m) { return m && m.a && root.wsMap[String(m.to)] !== undefined })
            .map(function(m) { return { address: root.bare(String(m.a)), to: Number(m.to), why: String(m.why || "").slice(0, 80) } })
        }
      }
    }
    onExited: { root.aiGiveUp.stop(); root.aiBusy = false; stdinEnabled = true }
  }
  // A suggested move, taken: the window goes there, the screen stays.
  function aiMove(address, to) {
    if (!(to > 0)) return
    Hyprland.refreshToplevels()
    dispatch('hl.dsp.window.move({ workspace = "' + Number(to) + '", window = "address:' + addr(address) + '", follow = false })')
    aiMoves = aiMoves.filter(function(m) { return bare(m.address) !== bare(address) })
    areasRead.restart()
  }
}
