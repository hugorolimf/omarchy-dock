import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import QtQuick

// Layer of the dock between DockActions and DockPins (see DockCore): the
// single workspace button and its overview (AreasWindow): one card per
// workspace of this monitor, with its windows where they really are. Also
// where a dragged window can be dropped (WindowDrop): the strip's tiles, or,
// with the button, the button itself and the overview's cards.
DockActions {
  id: root

  // areasOpen: the overview's surface is mapped; areasShown: faded in (it
  // fades out before the surface goes). areasDrop: opened by a window being
  // dragged onto the button, so it takes no input and doesn't dim the screen.
  property bool areasOpen: false
  property bool areasShown: false
  property bool areasDrop: false
  // Bumped when window places were read again.
  property int areasTick: 0
  // The button and the overview (they set themselves), for their places.
  property Item wsButtonItem: null
  property Item areasView: null

  // First id of this monitor's block of ten, and the first free one in it
  // (the "new workspace" card; -1 when all ten are taken).
  readonly property int wsBase: currentWs > 0 ? Math.floor((currentWs - 1) / 10) * 10 : 0
  readonly property int newWsId: {
    if (currentWs <= 0) return -1
    var used = ({}), all = []
    try { all = Hyprland.workspaces.values || [] } catch (e) {}
    for (var i = 0; i < all.length; i++) used[all[i].id] = true
    for (var k in wsMap) used[Number(k)] = true
    for (var n = 1; n <= 10; n++) if (!used[wsBase + n]) return wsBase + n
    return -1
  }

  function openAreas(drop) {
    menuIndex = -1
    areasEnd.stop()
    areasDrop = !!drop
    areasOpen = true
    areasShown = true
    Hyprland.refreshToplevels()
    areasTick++
    areasRead.restart()
  }
  function closeAreas() {
    areasShown = false
    areasEnd.restart()
  }
  function toggleAreas() { if (areasShown) closeAreas(); else openAreas(false) }
  function goArea(id) {
    closeAreas()
    if (id > 0 && id !== currentWs) focusWorkspace(id)
  }
  property Timer areasEnd: Timer {
    interval: 260
    onTriggered: { root.areasOpen = false; root.areasDrop = false }
  }
  // refreshToplevels answers asynchronously: read the places once it has.
  property Timer areasRead: Timer {
    interval: 160
    onTriggered: root.areasTick++
  }
  onWsButtonChanged: if (!wsButton && areasOpen) closeAreas()

  // Windows on a workspace, in this screen's coordinates, back to front:
  // [{ address, x, y, w, h, toplevel, appId }].
  function areaWindows(id) {
    var list = [], out = [], from = minimizedFrom()
    try { list = Hyprland.toplevels.values || [] } catch (e) {}
    for (var i = 0; i < list.length; i++) {
      var t = list[i], o = t.lastIpcObject || ({}), ws = t.workspace
      if (!ws || o.mapped === false) continue
      // Minimized windows count for the workspace they left.
      var down = String(ws.name) === "special:minimized"
      if ((down ? from[addr(t.address)] : ws.id) !== id) continue
      out.push(windowEntry(t, o, down))
    }
    // Minimized ones first here, so they come last once reversed.
    out.sort(function(a, b) { return (b.minimized - a.minimized) || (b.order - a.order) })
    return out
  }
  function windowEntry(t, o, down) {
    var id = hyprAppId(t), title = t.title || o.title || ""
    return { address: String(t.address || ""), toplevel: t.wayland || null, appId: id, title: shortTitle(title, id),
             working: agentWorking(title), minimized: down ? 1 : 0,
             order: typeof o.focusHistoryID === "number" ? o.focusHistoryID : 0 }
  }
  // Minimized windows that no workspace of this monitor claims (the
  // windowing script didn't note where they left, or it is gone): shown as
  // a group of their own in the overview, so none is ever lost.
  function looseMinimized() {
    var list = [], out = [], from = minimizedFrom()
    try { list = Hyprland.toplevels.values || [] } catch (e) {}
    for (var i = 0; i < list.length; i++) {
      var t = list[i], ws = t.workspace
      if (!ws || String(ws.name) !== "special:minimized") continue
      var home = from[addr(t.address)], id = hyprAppId(t)
      if ((home > 0 && wsMap[String(home)] !== undefined) || !id || ignored(id)) continue
      // Another monitor's dock lists the ones that left its workspaces.
      if (home > 0 && Math.floor((home - 1) / 10) * 10 !== wsBase) continue
      out.push(windowEntry(t, t.lastIpcObject || ({}), true))
    }
    return out
  }

  // What a window says it is: its title, without the glyph Claude Code puts
  // in front of the session name; and the app's name ("Terminal" for any).
  function cleanTitle(title) {
    return String(title || "").replace(/^[✳✻✽✶✢◐-◓⠀-⣿]\s+/, "")
  }
  // Claude Code spins a glyph in front of the session name while the model
  // writes (a star otherwise): that window is working.
  function agentWorking(title) {
    var m = /^([✳✻✽✶✢◐-◓⠀-⣿])\s+/.exec(String(title || ""))
    return !!m && "✳✻✽✶✢".indexOf(m[1]) < 0
  }
  // The title without the app's own name at the end ("… - Google Chrome"):
  // the icon next to it already says which app it is.
  function shortTitle(title, appId) {
    var t = cleanTitle(title), n = appLabel(appId)
    if (!n) return t
    var i = t.toLowerCase().lastIndexOf(n.toLowerCase())
    if (i > 3 && /[-—–|]\s*$/.test(t.slice(0, i))) t = t.slice(0, i).replace(/\s*[-—–|]\s*$/, "")
    return t
  }
  readonly property var terminals: ["foot", "kitty", "alacritty", "ghostty", "wezterm", "org.wezfurlong.wezterm", "xterm", "com.mitchellh.ghostty"]
  function appLabel(appId) {
    var id = String(appId || "")
    if (terminals.indexOf(id.toLowerCase()) >= 0) return "Terminal"
    var e = entryFor(id)
    return e && e.name ? e.name : id
  }

  // Names the user gives workspaces in the overview (F2): id -> name, in
  // <stateDir>/area-names.json. Two swapped workspaces swap names too.
  property var areaNames: ({})
  FileView {
    id: namesFile
    path: root.stateDir + "/area-names.json"
    watchChanges: true
    printErrors: false
    onFileChanged: reload()
    onLoaded: { try { root.areaNames = JSON.parse(text()) || ({}) } catch (e) { root.areaNames = ({}) } }
  }
  function saveAreaNames(names) {
    areaNames = names
    namesFile.setText(JSON.stringify(names, null, 2) + "\n")
  }
  function setAreaName(id, name) {
    var n = Object.assign({}, areaNames)
    name = String(name || "").trim()
    if (name) n[String(id)] = name
    else delete n[String(id)]
    saveAreaNames(n)
  }
  function swapKeys(map, a, b) {
    var n = Object.assign({}, map), va = n[String(a)], vb = n[String(b)]
    if (vb) n[String(a)] = vb; else delete n[String(a)]
    if (va) n[String(b)] = va; else delete n[String(b)]
    return va || vb ? n : null
  }
  function swapAreas(a, b) {
    var names = swapKeys(areaNames, a, b), colors = swapKeys(areaColors, a, b)
    if (names) saveAreaNames(names)
    if (colors) saveAreaColors(colors)
    swapWorkspaces(a, b)
  }

  // A colour the user gives a workspace (the dots in the overview, or F3):
  // id -> colour, in <stateDir>/area-colors.json. Quiet tones; it shows on
  // the workspace's number, the highlight and the dock's button.
  readonly property var areaPalette: ["#6b9bff", "#4fb3d9", "#56b6a6", "#7fb86a", "#b5c15a", "#e0b05a", "#dd8a5e", "#e06c75", "#e58fb5", "#b98ad6", "#8b8fe8", "#9aa3b5"]
  readonly property var areaPaletteNames: ["blue", "cyan", "teal", "green", "lime", "amber", "orange", "red", "pink", "purple", "indigo", "grey"]
  property var areaColors: ({})
  FileView {
    id: colorsFile
    path: root.stateDir + "/area-colors.json"
    watchChanges: true
    printErrors: false
    onFileChanged: reload()
    onLoaded: { try { root.areaColors = JSON.parse(text()) || ({}) } catch (e) { root.areaColors = ({}) } }
  }
  function saveAreaColors(colors) {
    areaColors = colors
    colorsFile.setText(JSON.stringify(colors, null, 2) + "\n")
  }
  function setAreaColor(id, color) {
    var n = Object.assign({}, areaColors)
    if (color) n[String(id)] = color
    else delete n[String(id)]
    saveAreaColors(n)
  }
  // Next colour of the palette, then none again.
  function cycleAreaColor(id) {
    var i = areaPalette.indexOf(areaColors[String(id)] || "")
    setAreaColor(id, i + 1 < areaPalette.length ? areaPalette[i + 1] : "")
  }

  // What the overview needs from Hyprland, in a file of Omarchy's toggles
  // folder, written by areas-lua.sh only while the overview is on (single
  // workspace button) and when missing or out of date; turned off, the
  // file is removed: blur behind the cards (only where something is drawn)
  // and Super + Tab, which says so in <stateDir>/areas-key ("seq monitor")
  // for the dock of that monitor.
  readonly property string areasLua: !wsButton ? "" : [
    "-- io.github.hugorolimf.dock: workspace overview (no blur, no animation; Super + Tab opens it).",
    "-- Written by the dock while its single workspace button is on; turning it off removes this file.",
    "hl.layer_rule({ name = \"hugorolimf-dock-areas\", match = { namespace = \"hugorolimf-dock-areas\" }, blur = false, no_anim = true, animation = \"none\" })",
    "local n = os.time() * 100",
    "hl.unbind(\"SUPER + TAB\")",
    "hl.bind(\"SUPER + TAB\", function()",
    "  n = n + 1",
    "  local m = hl.get_active_monitor()",
    "  local f = io.open(\"" + stateDir + "/areas-key\", \"w\")",
    "  if f then f:write(string.format(\"%d %s\\n\", n, m and m.name or \"\")) f:close() end",
    "end, { description = \"Workspace overview (Glass Dock)\" })"
  ].join("\n")
  readonly property string areasLuaScript: String(Qt.resolvedUrl("areas-lua.sh")).replace(/^[a-z]+:\/\//, "")
  function writeAreasLua() {
    Quickshell.execDetached(["bash", areasLuaScript,
      (Quickshell.env("XDG_STATE_HOME") || Quickshell.env("HOME") + "/.local/state") + "/omarchy/toggles/hypr/hugorolimf-dock-areas.lua",
      areasLua, stateDir, wsButton ? "1" : "0"])
  }
  // Settings load a moment after the dock starts: write once they have.
  property Timer areasLuaSoon: Timer { interval: 1500; running: true; onTriggered: root.writeAreasLua() }
  onAreasLuaChanged: areasLuaSoon.restart()

  // Super + Tab on this monitor: open the overview; again, the next card.
  property real areasKeySeq: -1
  FileView {
    id: keyFile
    path: root.stateDir + "/areas-key"
    watchChanges: true
    printErrors: false
    onFileChanged: reload()
    onLoaded: {
      var f = String(text() || "").trim().split(" ")
      if (f.length < 2) { if (root.areasKeySeq < 0) root.areasKeySeq = 0; return }
      if (Number(f[0]) === root.areasKeySeq) return
      var first = root.areasKeySeq < 0
      root.areasKeySeq = Number(f[0])
      if (first || !root.wsButton || f[1] !== root.monitorName) return
      if (root.areasShown && !root.areasDrop && root.areasView) root.areasView.step(1)
      else root.openAreas(false)
    }
    onLoadFailed: root.areasKeySeq = 0
  }

  // Where a dragged window can go: [{ id, x, y, w, h, big }], screen-local.
  // With the button: the button stands for the new workspace (hovering it
  // opens the overview), then every card.
  function dropRects() {
    var out = []
    if (!wsButton) {
      if (!wsStrip) return out
      for (var i = 0; i < workspaceList.length; i++) {
        var r = wsStrip.tileRect(workspaceList[i].id)
        if (r) out.push({ id: workspaceList[i].id, x: r.x, y: r.y, w: r.w, h: r.h, big: false })
      }
      return out
    }
    if (areasOpen && areasView) out = areasView.cardRects()
    var b = wsButtonItem ? wsButtonItem.rect() : null
    if (b && newWsId > 0) out.push({ id: newWsId, x: b.x, y: b.y, w: b.w, h: b.h, big: false })
    return out
  }
  // The place for a workspace; when it has two (the new one: its card and
  // the button), the one under the pointer.
  function dropRect(id, x, y) {
    var list = dropRects(), found = null
    for (var i = 0; i < list.length; i++) {
      var r = list[i]
      if (r.id !== id) continue
      var inside = x >= r.x - 8 && x <= r.x + r.w + 8 && y >= r.y - 8 && y <= r.y + r.h + 8
      if (!found || inside) found = r
    }
    return found
  }
  function dropKnows(ws) {
    if (wsMap[String(ws)] !== undefined) return wsButton || !!wsStrip
    return wsButton && ws > 0 && ws === newWsId
  }
}
