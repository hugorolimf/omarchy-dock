import QtQuick

// Which thumbnails of the workspace overview (AreasWindow) show a live
// capture: only those of bands in sight in the list and tiles that fit in
// their band (not clipped), top to bottom, left to right, at most "cap" at
// once. Every other tile shows the app's icon. live: { address: true }.
QtObject {
  id: budget
  required property var overview
  required property var list
  // Width of a band (AreaBand: the list less its margins).
  required property real bandW
  readonly property int cap: 12
  readonly property var live: {
    var out = ({}), n = 0
    if (!overview.dock.areasShown) return out
    var top = list.contentY, bottom = top + list.height, bands = overview.bands
    for (var i = 0; i < bands.length && n < cap; i++) {
      var b = bands[i]
      // The tiles sit 8 px inside a band that is 8 px shorter than its slot.
      if (b.y + b.h - 16 <= top || b.y + 8 >= bottom) continue
      var tw = overview.tileWidth(b.wins.length, bandW)
      for (var j = 0; j < b.wins.length && n < cap; j++) {
        if (overview.leftW + j * (tw + overview.tileGap) + tw > bandW) break
        out[b.wins[j].address] = true
        n++
      }
    }
    return out
  }
}
