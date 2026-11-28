.pragma library

// ---------------------------------------------------------------------------
// Eleven Snap settings — edit this file, then re-run install.sh
// ---------------------------------------------------------------------------

// Each layout is a list of zones: [x, y, width, height] as fractions (0–1)
// of the screen's usable area (panels excluded).
var layouts = [
    { name: "Halves",          zones: [[0, 0, 0.5, 1], [0.5, 0, 0.5, 1]] },
    { name: "Two-thirds",      zones: [[0, 0, 2/3, 1], [2/3, 0, 1/3, 1]] },
    { name: "Thirds",          zones: [[0, 0, 1/3, 1], [1/3, 0, 1/3, 1], [2/3, 0, 1/3, 1]] },
    { name: "Half + quarters", zones: [[0, 0, 0.5, 1], [0.5, 0, 0.5, 0.5], [0.5, 0.5, 0.5, 0.5]] },
    { name: "Quarters",        zones: [[0, 0, 0.5, 0.5], [0.5, 0, 0.5, 0.5], [0, 0.5, 0.5, 0.5], [0.5, 0.5, 0.5, 0.5]] },
    { name: "Wide centre",     zones: [[0, 0, 0.25, 1], [0.25, 0, 0.5, 1], [0.75, 0, 0.25, 1]] }
];

// What dragging to an edge/corner does: [layoutIndex, zoneIndex]
var edges = {
    left:        [0, 0],
    right:       [0, 1],
    topLeft:     [4, 0],
    topRight:    [4, 1],
    bottomLeft:  [4, 2],
    bottomRight: [4, 3]
};

var gap = 6;              // px around snapped windows
var edgeThreshold = 3;    // px from left/right edge that triggers edge snap
var cornerSize = 140;     // px from top/bottom on a side edge that counts as a corner
var topTrigger = 4;       // px from top edge that slides the layout strip in
var assistEnabled = true; // show Snap Assist after snapping
var restoreSize = true;   // dragging a snapped window out restores its old size

// KDE custom tiling (the layout you draw in the Meta+T editor)
var useKdeLayout = true;    // add it to the strip as its own layout
var kdeLayoutFirst = true;  // show it first (false = last)
var kdeTilesNative = true;  // snap into real KDE tiles, so they resize together like Shift+drag

// Pixel rect for a zone inside a work area (outer edges get a full gap,
// edges shared with another zone get half, so neighbours sit `gap` apart).
function zoneRect(area, z, g) {
    var x = area.x + z[0] * area.width;
    var y = area.y + z[1] * area.height;
    var w = z[2] * area.width;
    var h = z[3] * area.height;
    var l = z[0] < 0.001 ? g : g / 2;
    var t = z[1] < 0.001 ? g : g / 2;
    var r = z[0] + z[2] > 0.999 ? g : g / 2;
    var b = z[1] + z[3] > 0.999 ? g : g / 2;
    return {
        x: Math.round(x + l),
        y: Math.round(y + t),
        width: Math.round(w - l - r),
        height: Math.round(h - t - b)
    };
}
