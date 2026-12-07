import QtQuick
import org.kde.kwin
import org.kde.plasma.core as PlasmaCore
import org.kde.kirigami as Kirigami
import "layouts.js" as Cfg

Item {
    id: root

    readonly property color hl: Kirigami.Theme.highlightColor
    readonly property color fg: Kirigami.Theme.textColor
    readonly property color bg: Kirigami.Theme.backgroundColor
    readonly property int maximizeArea: (typeof KWin !== "undefined" && KWin.MaximizeArea !== undefined) ? KWin.MaximizeArea : 2

    // ---------------- drag state ----------------
    property var dragWindow: null
    property var dragOutput: null
    property rect ovGeo: Qt.rect(0, 0, 1, 1)
    property bool stripShown: false
    property var target: null        // { layout, zone }
    property var preview: null       // global rect or null

    // ---------------- assist / picker state ----------------
    property string mode: ""         // "", "picker", "assist"
    property rect asGeo: Qt.rect(0, 0, 1, 1)
    property var assist: null        // { layout, remaining: [zi], output, used: [win] }
    property var assistZone: null    // local rect of the zone being filled
    property var assistOthers: []    // local rects of the other empty zones
    property var assistModel: []
    property var pickerWindow: null
    property var pickerOutput: null

    // internalId -> { w, h, sw, sh }  (pre-snap size + snapped size)
    property var saved: ({})

    // layouts shown in the strip: your KDE (Meta+T) layout + the ones in layouts.js
    property var layouts: Cfg.layouts

    // ---------------------------------------------------------------- settings
    // Defaults live in layouts.js; System Settings › Window Management › KWin Scripts
    // › Eleven Snap (configure) overrides them via kwinrc [Script-elevensnap].
    property var cfg: defaults()

    function defaults() {
        return {
            layouts: Cfg.layouts, edges: Cfg.edges, gap: Cfg.gap,
            edgeThreshold: Cfg.edgeThreshold, cornerSize: Cfg.cornerSize, topTrigger: Cfg.topTrigger,
            edgeSnap: true, topStrip: true,
            assistEnabled: Cfg.assistEnabled, restoreSize: Cfg.restoreSize, thumbSize: 3, topMaximize: true, closeFromAssist: true, stripSize: 1,
            shakeMinimize: true, shakeSensitivity: 1,
            useKdeLayout: Cfg.useKdeLayout, kdeLayoutFirst: Cfg.kdeLayoutFirst, kdeTilesNative: Cfg.kdeTilesNative
        };
    }

    function readCfg(key, def) {
        try {
            var v = KWin.readConfig(key, def);
            return (v === undefined || v === null) ? def : v;
        } catch (e) { return def; }
    }
    function cfgBool(key, def) { var v = readCfg(key, def); return v === true || v === "true" || v === 1; }
    function cfgInt(key, def, lo, hi) {
        var v = parseInt(readCfg(key, def), 10);
        if (isNaN(v)) v = def;
        return Math.max(lo, Math.min(hi, v));
    }
    // "2,1" -> [1, 0]  (settings count from 1, as shown in the strip)
    function cfgEdge(key, def) {
        var parts = String(readCfg(key, "")).split(/[\s,]+/).filter(function (x) { return x !== ""; }).map(Number);
        if (parts.length === 2 && parts[0] >= 1 && parts[1] >= 1) return [parts[0] - 1, parts[1] - 1];
        return def;
    }
    function validLayouts(arr) {
        if (!Array.isArray(arr) || arr.length === 0) return false;
        for (var i = 0; i < arr.length; i++) {
            var z = arr[i] && arr[i].zones;
            if (!Array.isArray(z) || z.length === 0) return false;
            for (var j = 0; j < z.length; j++)
                if (!Array.isArray(z[j]) || z[j].length !== 4 || z[j].some(function (n) { return typeof n !== "number"; })) return false;
        }
        return true;
    }

    // Pick the column count that gives the biggest cards that still fit the zone.
    // Card = thumbnail + caption, about 4:3. Falls back to scrolling if there are lots.
    readonly property var thumbMax: [300, 480, 720, 100000]
    property real assistAspect: 16 / 9   // shape of the screen, so previews fill their cards
    readonly property var stripTile: [[92, 58], [120, 76], [150, 94]][cfg.stripSize] || [120, 76]
    // Card = preview (same shape as the screen) + caption row. Pick the column count
    // that gives the biggest cards that still fit the zone; scroll if there are lots.
    readonly property int cardChrome: 56     // margins + padding + caption, in px
    function fitGrid(n, W, H) {
        n = Math.max(1, n);
        var maxW = thumbMax[cfg.thumbSize] || 720, a = Math.max(0.5, assistAspect);
        var best = { cols: 1, w: 0, h: 0 };
        for (var c = 1; c <= n; c++) {
            var r = Math.ceil(n / c);
            var w = Math.min(W / c, maxW, (H / r - cardChrome) * a + 28);
            if (w > best.w + 0.5) best = { cols: c, w: w, h: 0 };
        }
        if (best.w < 200) {
            best.cols = Math.max(1, Math.floor(W / 220));
            best.w = Math.min(W / best.cols, maxW);
        }
        best.w = Math.floor(best.w);
        best.h = Math.floor((best.w - 28) / a + cardChrome);
        return best;
    }

    function loadConfig() {
        var d = defaults(), c = defaults();
        c.edgeSnap = cfgBool("EdgeSnap", true);
        c.topStrip = cfgBool("TopStrip", true);
        c.gap = cfgInt("Gap", d.gap, 0, 64);
        c.edgeThreshold = cfgInt("EdgeThreshold", d.edgeThreshold, 1, 40);
        c.cornerSize = cfgInt("CornerSize", d.cornerSize, 0, 600);
        c.assistEnabled = cfgBool("AssistEnabled", d.assistEnabled);
        c.restoreSize = cfgBool("RestoreSize", d.restoreSize);
        c.topMaximize = cfgBool("TopMaximize", d.topMaximize);
        c.closeFromAssist = cfgBool("CloseFromAssist", d.closeFromAssist);
        c.thumbSize = cfgInt("ThumbnailSize", d.thumbSize, 0, 3);
        c.stripSize = cfgInt("StripSize", d.stripSize, 0, 2);
        c.shakeMinimize = cfgBool("ShakeMinimize", d.shakeMinimize);
        c.shakeSensitivity = cfgInt("ShakeSensitivity", d.shakeSensitivity, 0, 2);
        c.useKdeLayout = cfgBool("UseKdeLayout", d.useKdeLayout);
        c.kdeLayoutFirst = cfgBool("KdeLayoutFirst", d.kdeLayoutFirst);
        c.kdeTilesNative = cfgBool("KdeTilesNative", d.kdeTilesNative);

        var json = String(readCfg("LayoutsJson", "")).trim();
        if (json !== "") {
            try {
                var arr = JSON.parse(json);
                if (validLayouts(arr)) c.layouts = arr;
                else log("custom layouts ignored: expected [{\"zones\": [[x, y, w, h], ...]}, ...]");
            } catch (e) { log("custom layouts ignored: " + e); }
        }

        var keys = { left: "EdgeLeft", right: "EdgeRight", topLeft: "EdgeTopLeft",
                     topRight: "EdgeTopRight", bottomLeft: "EdgeBottomLeft", bottomRight: "EdgeBottomRight" };
        c.edges = {};
        for (var k in keys) c.edges[k] = cfgEdge(keys[k], d.edges[k]);

        cfg = c;
        layouts = c.layouts;
        log("settings loaded (" + c.layouts.length + " layouts)");
    }

    Connections {
        target: typeof Options !== "undefined" ? Options : null
        ignoreUnknownSignals: true
        function onConfigChanged() { root.loadConfig(); }
    }

    function log(m) { console.warn("elevensnap: " + m); }

    // ---------------------------------------------------------------- helpers
    function idOf(w) { return String(w.internalId); }

    // Declarative scripts expose Workspace.windows (a list), not windowList()
    function allWindows() {
        var src = Workspace.windows || [];
        var out = [];
        for (var i = 0; i < src.length; i++) out.push(src[i]);
        return out;
    }

    function eligible(w) {
        return w && w.normalWindow && w.moveable && w.resizeable && !w.fullScreen;
    }

    function onCurrentDesktop(w) {
        if (w.onAllDesktops) return true;
        var ds = w.desktops || [];
        for (var i = 0; i < ds.length; i++)
            if (ds[i] === Workspace.currentDesktop) return true;
        return ds.length === 0;
    }

    function onCurrentActivity(w) {
        var acts = w.activities || [];
        return acts.length === 0 || acts.indexOf(Workspace.currentActivity) !== -1;
    }

    function outputAt(p) {
        var ss = Workspace.screens, best = null, bd = Number.MAX_VALUE;
        for (var i = 0; i < ss.length; i++) {
            var g = ss[i].geometry;
            var dx = Math.max(g.x - p.x, 0, p.x - (g.x + g.width - 1));
            var dy = Math.max(g.y - p.y, 0, p.y - (g.y + g.height - 1));
            var d = dx * dx + dy * dy;
            if (d < bd) { bd = d; best = ss[i]; }
        }
        return best || Workspace.activeScreen;
    }

    // true when there is no other monitor just past this edge
    function realEdge(c, dx, dy, out) {
        return outputAt(Qt.point(c.x + dx * 4, c.y + dy * 4)) === out;
    }

    function workArea(out) {
        return Workspace.clientArea(maximizeArea, out || Workspace.activeScreen, Workspace.currentDesktop);
    }

    // L is a layout object ({ zones, kde?, tiles? })
    function zonePx(L, zi, out) {
        if (L.kde && L.tiles && cfg.kdeTilesNative) {
            try {
                var a = L.tiles[zi].absoluteGeometry;
                if (a && a.width > 0) return { x: a.x, y: a.y, width: a.width, height: a.height };
            } catch (e) {}
        }
        return Cfg.zoneRect(workArea(out), L.zones[zi], cfg.gap);
    }

    // ------------------------------------------------- KDE custom tiling
    property bool tileDebugDone: false

    // Find the root of your Meta+T layout; the API differs between Plasma 6.x releases
    function kdeRootTile(out) {
        var dbg = !tileDebugDone;
        tileDebugDone = true;
        var attempts = [
            ["rootTile(output, desktop)", function () { return Workspace.rootTile(out, Workspace.currentDesktop); }],
            ["tilingForScreen(output).rootTile", function () { return Workspace.tilingForScreen(out).rootTile; }],
            ["tilingForScreen(name).rootTile", function () { return Workspace.tilingForScreen(out.name).rootTile; }],
            ["tilingForScreen(output).rootTileForDesktop", function () { return Workspace.tilingForScreen(out).rootTileForDesktop(Workspace.currentDesktop); }]
        ];
        for (var i = 0; i < attempts.length; i++) {
            try {
                var t = attempts[i][1]();
                if (dbg) log("tiling: " + attempts[i][0] + " -> " + t);
                if (t) return t;
            } catch (e) {
                if (dbg) log("tiling: " + attempts[i][0] + " failed: " + e);
            }
        }
        return null;
    }

    function kdeLayout(out) {
        if (!cfg.useKdeLayout || !out) return null;
        try {
            var rootTile = kdeRootTile(out);
            if (!rootTile) { log("no KDE root tile found for " + out.name); return null; }
            var leaves = [];
            (function walk(t) {
                var ch = t.tiles || [];
                if (ch.length === 0) { leaves.push(t); return; }
                for (var i = 0; i < ch.length; i++) walk(ch[i]);
            })(rootTile);
            if (leaves.length < 2) {
                log("KDE layout has " + leaves.length + " tile(s); draw at least 2 in the Meta+T editor");
                return null;
            }

            var area = workArea(out);
            var zones = [];
            for (var i = 0; i < leaves.length; i++) {
                var a = leaves[i].absoluteGeometry;
                var r = leaves[i].relativeGeometry;
                if (a && a.width > 0 && area.width > 0)
                    zones.push([(a.x - area.x) / area.width, (a.y - area.y) / area.height,
                                a.width / area.width, a.height / area.height]);
                else
                    zones.push([r.x, r.y, r.width, r.height]);
            }
            return { name: "KDE layout", kde: true, zones: zones, tiles: leaves };
        } catch (e) {
            log("KDE tiling not available: " + e);
            return null;
        }
    }

    function buildLayouts(out) {
        var list = cfg.layouts.slice();
        var k = kdeLayout(out);
        if (k) { if (cfg.kdeLayoutFirst) list.unshift(k); else list.push(k); }
        layouts = list;
    }

    function later(fn, ms) {
        laterTimer.fn = fn;
        laterTimer.interval = ms || 80;
        laterTimer.restart();
    }

    // ------------------------------------------------------------- snapping
    function snap(w, L, zi, out) {
        if (!w || !L) return;
        var id = idOf(w);

        // KDE tile: hand the window to KWin's own tiling (it restores itself when dragged out)
        if (L.kde && L.tiles && cfg.kdeTilesNative) {
            try {
                if (w.minimized) w.minimized = false;
                w.setMaximize(false, false);
                w.tile = L.tiles[zi];
                if (w.tile === L.tiles[zi]) { delete saved[id]; return; }
            } catch (e) { log("native tile failed, using geometry: " + e); }
        }

        var r = zonePx(L, zi, out);
        var fg0 = w.frameGeometry;
        if (!saved[id]) saved[id] = { w: fg0.width, h: fg0.height };
        try { if (w.tile) w.tile = null; } catch (e) {}
        if (w.minimized) w.minimized = false;
        w.setMaximize(false, false);
        w.frameGeometry = Qt.rect(r.x, r.y, r.width, r.height);
        var g = w.frameGeometry;
        saved[id].sw = g.width;
        saved[id].sh = g.height;
    }

    function restore(w) {
        var id = idOf(w), s = saved[id];
        if (!s) return;
        delete saved[id];
        var g = w.frameGeometry;
        // only if the user hasn't resized it since we snapped it
        if (Math.abs(g.width - s.sw) > 2 || Math.abs(g.height - s.sh) > 2) return;
        var c = Workspace.cursorPos;
        var area = workArea(outputAt(c));
        var nx = Math.max(area.x, Math.min(c.x - s.w / 2, area.x + area.width - s.w));
        var ny = Math.max(area.y, Math.min(g.y, area.y + area.height - s.h));
        w.frameGeometry = Qt.rect(Math.round(nx), Math.round(ny), s.w, s.h);
    }

    // ------------------------------------------------------------- dragging
    function onMoveStart(w) {
        if (!eligible(w)) return;
        if (mode !== "") closeAssist();
        dragWindow = w;
        dragOutput = null;
        target = null;
        preview = null;
        stripShown = false;
        shake = null;
        dragTimer.start();
    }

    function onMoveFinish(w) {
        if (w !== dragWindow) return;
        dragTimer.stop();
        var t = target, out = dragOutput;
        dragWindow = null;
        target = null;
        preview = null;
        stripShown = false;
        dragOverlay.visible = false;

        if (t && t.max) {
            later(function () {
                try { if (w.tile) w.tile = null; } catch (e) {}
                w.setMaximize(true, true);
            });
        } else if (t) {
            later(function () {
                snap(w, t.L, t.zone, out);
                if (cfg.assistEnabled) openAssist(w, t.L, t.zone, out);
            });
        } else if (cfg.restoreSize && saved[idOf(w)]) {
            later(function () { restore(w); });
        }
    }

    function updateDrag() {
        var w = dragWindow;
        if (!w) { dragTimer.stop(); return; }
        if (w.resize) { dragTimer.stop(); dragWindow = null; dragOverlay.visible = false; return; }
        if (!w.move) return;

        var c = Workspace.cursorPos;
        if (cfg.shakeMinimize) shakeStep(w, c);
        var out = outputAt(c);
        if (out !== dragOutput) {
            dragOutput = out;
            ovGeo = out.geometry;
            buildLayouts(out);
        }
        if (!dragOverlay.visible) dragOverlay.visible = true;

        var g = ovGeo;
        var lx = c.x - g.x, ly = c.y - g.y;
        var t = null;

        // layout strip at the top
        if (cfg.topStrip && ly <= cfg.topTrigger && realEdge(c, 0, -1, out)) {
            stripShown = true;
        } else if (stripShown) {
            var m = 30;
            var inside = lx >= dragStrip.x - m && lx <= dragStrip.x + dragStrip.width + m
                      && ly <= 12 + dragStrip.height + m;
            if (!inside) stripShown = false;
        }

        if (stripShown) {
            var hit = dragStrip.hitTest(lx, ly);
            if (hit) {
                t = { L: layouts[hit.layout], zone: hit.zone, idx: hit.layout };
            } else if (cfg.topMaximize) {
                // at the top but not on a layout: maximize (unless over the strip's own background)
                var inStrip = lx >= dragStrip.x && lx <= dragStrip.x + dragStrip.width
                           && ly >= 12 && ly <= 12 + dragStrip.height;
                if (!inStrip) t = { max: true };
            }
        } else if (cfg.edgeSnap) {
            var atL = lx <= cfg.edgeThreshold && realEdge(c, -1, 0, out);
            var atR = lx >= g.width - 1 - cfg.edgeThreshold && realEdge(c, 1, 0, out);
            if (atL || atR) {
                var top = ly < cfg.cornerSize, bottom = ly > g.height - cfg.cornerSize;
                var key = atL ? (top ? "topLeft" : bottom ? "bottomLeft" : "left")
                              : (top ? "topRight" : bottom ? "bottomRight" : "right");
                var e = cfg.edges[key];
                if (e && cfg.layouts[e[0]]) t = { L: cfg.layouts[e[0]], zone: e[1], idx: -1 };
            }
        }

        target = t;
        var onStrip = t && stripShown && !t.max;
        dragStrip.hoverLayout = onStrip ? t.idx : -1;
        dragStrip.hoverZone = onStrip ? t.zone : -1;
        if (t && t.max) {
            var a = workArea(out);
            preview = { x: a.x, y: a.y, width: a.width, height: a.height };
        } else {
            preview = t ? zonePx(t.L, t.zone, out) : null;
        }
    }

    // ------------------------------------------------- shake to minimize
    // Like Aero Shake: grab a window by its title bar and wiggle it quickly
    // to minimize every other window; wiggle it again to bring them back.
    property var shake: null          // per-drag tracking state
    property var shakeHidden: []      // windows the last shake minimized
    property var shakeOwner: null     // the window that was shaken
    // [distance each swing must cover in px, swings needed, within ms] for Low / Medium / High
    readonly property var shakeTuning: [[70, 5, 900], [45, 4, 800], [28, 3, 700]]

    function shakeAxis(s, axis, v, now, dist) {
        var dir = s["dir" + axis], ext = s["ext" + axis], d = v - ext;
        if (dir === 0) {
            if (Math.abs(d) >= dist) { s["dir" + axis] = d > 0 ? 1 : -1; s["ext" + axis] = v; }
        } else if ((d > 0 ? 1 : d < 0 ? -1 : 0) === dir) {
            s["ext" + axis] = v;                       // still swinging the same way
        } else if (Math.abs(d) >= dist) {              // turned back far enough: one swing
            s.turns.push(now);
            s["dir" + axis] = -dir;
            s["ext" + axis] = v;
        }
    }

    function shakeStep(w, c) {
        var now = Date.now();
        var t = shakeTuning[cfg.shakeSensitivity] || shakeTuning[1];
        var s = shake;
        if (!s) {
            shake = { dirX: 0, dirY: 0, extX: c.x, extY: c.y, turns: [], fired: false };
            return;
        }
        if (s.fired) return;                          // once per drag
        shakeAxis(s, "X", c.x, now, t[0]);
        shakeAxis(s, "Y", c.y, now, t[0]);
        while (s.turns.length && now - s.turns[0] > t[2]) s.turns.shift();
        if (s.turns.length >= t[1]) {
            s.fired = true;
            shakeToggle(w);
        }
    }

    function shakeToggle(w) {
        var alive = shakeHidden.filter(function (x) {
            return allWindows().indexOf(x) !== -1 && x.minimized;
        });
        if (shakeOwner === w && alive.length) {
            for (var i = alive.length - 1; i >= 0; i--) alive[i].minimized = false;
            shakeHidden = [];
            shakeOwner = null;
            Workspace.activeWindow = w;
            log("shake: restored " + alive.length + " windows");
            return;
        }
        var hidden = [];
        var all = allWindows();
        for (var j = 0; j < all.length; j++) {
            var o = all[j];
            if (o === w || !o.normalWindow || o.minimized || !o.minimizable || o.skipTaskbar) continue;
            if (!onCurrentDesktop(o) || !onCurrentActivity(o)) continue;
            if (w.transient && w.transientFor === o) continue;   // keep a dialog's parent
            o.minimized = true;
            hidden.push(o);
        }
        shakeHidden = hidden;
        shakeOwner = w;
        Workspace.activeWindow = w;
        log("shake: minimized " + hidden.length + " windows");
    }

    // --------------------------------------------------------- snap assist
    function openAssist(first, L, zi, out) {
        var rem = [];
        for (var i = 0; i < L.zones.length; i++)
            if (i !== zi) rem.push(i);
        assist = { layout: L, remaining: rem, output: out || Workspace.activeScreen, used: [first] };
        if (refreshAssist()) showInteractive("assist", assist.output);
        else closeAssist();
    }

    function candidates() {
        var list = [];
        var order = Workspace.stackingOrder || allWindows();
        for (var i = order.length - 1; i >= 0; i--) {   // most recent first
            var w = order[i];
            if (!eligible(w) || w.skipTaskbar) continue;
            if (!onCurrentDesktop(w) || !onCurrentActivity(w)) continue;
            if (assist.used.indexOf(w) !== -1) continue;
            list.push(w);
        }
        return list;
    }

    function refreshAssist() {
        if (!assist || assist.remaining.length === 0) return false;
        var c = candidates();
        if (c.length === 0) return false;
        var og = assist.output.geometry;
        function local(r) { return { x: r.x - og.x, y: r.y - og.y, width: r.width, height: r.height }; }
        assistZone = local(zonePx(assist.layout, assist.remaining[0], assist.output));
        var others = [];
        for (var i = 1; i < assist.remaining.length; i++)
            others.push(local(zonePx(assist.layout, assist.remaining[i], assist.output)));
        assistOthers = others;
        assistAspect = og.width / Math.max(1, og.height);
        assistModel = c;
        var f = fitGrid(c.length, assistZone.width - 28, assistZone.height - 28);
        log("assist: " + c.length + " windows, zone " + Math.round(assistZone.width) + "x" + Math.round(assistZone.height)
            + ", " + f.cols + " columns of " + f.w + "x" + f.h + " (size setting " + cfg.thumbSize + ")");
        return true;
    }

    // Close a window from its Snap Assist preview. If it's still open shortly after
    // (e.g. it asks "save changes?"), get out of the way and bring it to the front.
    function assistClose(w) {
        if (!w || !cfg.closeFromAssist) return;
        closeCheck.win = w;
        w.closeWindow();
        closeCheck.restart();
    }

    function assistPick(w) {
        if (!assist) return;
        var zi = assist.remaining.shift();
        snap(w, assist.layout, zi, assist.output);
        Workspace.activeWindow = w;
        assist.used.push(w);
        if (!refreshAssist()) closeAssist();
    }

    // ------------------------------------------------------ Meta+Z picker
    function openPicker() {
        var w = Workspace.activeWindow;
        if (!eligible(w)) return;
        if (mode !== "") { closeAssist(); return; }   // second press closes
        pickerWindow = w;
        pickerOutput = w.output || Workspace.activeScreen;
        buildLayouts(pickerOutput);
        pickStrip.hoverLayout = -1;
        pickStrip.hoverZone = -1;
        showInteractive("picker", pickerOutput);
    }

    function pickerPicked(li, zi) {
        var w = pickerWindow, out = pickerOutput, L = layouts[li];
        closeAssist();
        snap(w, L, zi, out);
        if (cfg.assistEnabled) later(function () { openAssist(w, L, zi, out); }, 30);
    }

    // ------------------------------------------------------ overlay control
    function showInteractive(m, out) {
        asGeo = out.geometry;
        mode = m;
        interactiveOverlay.visible = true;
        interactiveOverlay.requestActivate();
        asRoot.forceActiveFocus();
    }

    function closeAssist() {
        mode = "";
        assist = null;
        assistModel = [];
        assistOthers = [];
        assistZone = null;
        pickerWindow = null;
        interactiveOverlay.visible = false;
    }

    // ------------------------------------------------------ window hooks
    // Follow the active window with a Connections object (the window you
    // drag is always the active one). Unlike JS .connect() closures, this is
    // torn down cleanly when the script is unloaded/reloaded.
    Connections {
        id: moveConn
        target: Workspace.activeWindow
        ignoreUnknownSignals: true
        function onInteractiveMoveResizeStarted() { root.onMoveStart(moveConn.target); }
        function onInteractiveMoveResizeFinished() { root.onMoveFinish(moveConn.target); }
    }

    Connections {
        target: Workspace
        function onWindowRemoved(w) {
            var id = root.idOf(w);
            delete root.saved[id];
            if (w === root.shakeOwner) { root.shakeOwner = null; root.shakeHidden = []; }
            if (root.assist) {
                var i = root.assistModel.indexOf(w);
                if (i !== -1) {
                    root.assist.used.push(w);   // may still be in the stacking order while closing
                    if (!root.refreshAssist()) root.closeAssist();
                }
            }
        }
        function onCurrentDesktopChanged() { if (root.mode !== "") root.closeAssist(); }
    }

    Component.onCompleted: {
        loadConfig();
        log("loaded v1.5.0, screens: " + Workspace.screens.length);
    }

    ShortcutHandler {
        name: "Eleven Snap: Show Layouts"
        text: "Eleven Snap: Show snap layouts for the active window"
        sequence: "Meta+Z"
        onActivated: root.openPicker()
    }

    Timer {
        id: closeCheck
        property var win: null
        interval: 700
        onTriggered: {
            var w = win; win = null;
            if (w && root.mode === "assist" && root.assistModel.indexOf(w) !== -1) {
                root.closeAssist();
                Workspace.activeWindow = w;
            }
        }
    }
    Timer { id: dragTimer; interval: 16; repeat: true; onTriggered: root.updateDrag() }
    Timer {
        id: laterTimer
        property var fn: null
        interval: 80
        onTriggered: { var f = fn; fn = null; if (f) f(); }
    }

    // ================================================= drag overlay (click-through)
    PlasmaCore.Dialog {
        id: dragOverlay
        visible: false
        outputOnly: true
        type: PlasmaCore.Dialog.OnScreenDisplay
        location: PlasmaCore.Types.Floating
        backgroundHints: PlasmaCore.Types.NoBackground
        flags: Qt.FramelessWindowHint | Qt.WindowStaysOnTopHint | Qt.BypassWindowManagerHint
        x: root.ovGeo.x
        y: root.ovGeo.y

        mainItem: Item {
            width: root.ovGeo.width
            height: root.ovGeo.height

            Rectangle {
                id: previewRect
                opacity: root.preview ? 1 : 0
                visible: opacity > 0
                x: root.preview ? root.preview.x - root.ovGeo.x : x
                y: root.preview ? root.preview.y - root.ovGeo.y : y
                width: root.preview ? root.preview.width : width
                height: root.preview ? root.preview.height : height
                radius: 10
                color: Qt.rgba(root.hl.r, root.hl.g, root.hl.b, 0.22)
                border.width: 2
                border.color: root.hl
                Behavior on opacity { NumberAnimation { duration: 120 } }
                Behavior on x { enabled: previewRect.opacity > 0.5; NumberAnimation { duration: 110; easing.type: Easing.OutCubic } }
                Behavior on y { enabled: previewRect.opacity > 0.5; NumberAnimation { duration: 110; easing.type: Easing.OutCubic } }
                Behavior on width { enabled: previewRect.opacity > 0.5; NumberAnimation { duration: 110; easing.type: Easing.OutCubic } }
                Behavior on height { enabled: previewRect.opacity > 0.5; NumberAnimation { duration: 110; easing.type: Easing.OutCubic } }
            }

            LayoutStrip {
                id: dragStrip
                layouts: root.layouts
                tileW: root.stripTile[0]
                tileH: root.stripTile[1]
                anchors.horizontalCenter: parent.horizontalCenter
                y: root.stripShown ? 12 : -height - 20
                opacity: root.stripShown ? 1 : 0
                visible: opacity > 0
                Behavior on y { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }
                Behavior on opacity { NumberAnimation { duration: 120 } }
            }
        }
    }

    // ================================================= assist / picker overlay (interactive)
    PlasmaCore.Dialog {
        id: interactiveOverlay
        visible: false
        outputOnly: false
        type: PlasmaCore.Dialog.OnScreenDisplay
        location: PlasmaCore.Types.Floating
        backgroundHints: PlasmaCore.Types.NoBackground
        flags: Qt.FramelessWindowHint | Qt.WindowStaysOnTopHint
        x: root.asGeo.x
        y: root.asGeo.y

        mainItem: Item {
            id: asRoot
            width: root.asGeo.width
            height: root.asGeo.height
            focus: true
            Keys.onEscapePressed: root.closeAssist()

            Rectangle {
                anchors.fill: parent
                color: "black"
                opacity: root.mode === "assist" ? 0.18 : 0.06
            }

            // click anywhere empty = dismiss
            MouseArea {
                anchors.fill: parent
                acceptedButtons: Qt.LeftButton | Qt.RightButton
                onClicked: root.closeAssist()
            }

            // other empty zones (filled in turn)
            Repeater {
                model: root.mode === "assist" ? root.assistOthers : []
                delegate: Rectangle {
                    x: modelData.x; y: modelData.y
                    width: modelData.width; height: modelData.height
                    radius: 10
                    color: Qt.rgba(root.bg.r, root.bg.g, root.bg.b, 0.25)
                    border.width: 2
                    border.color: Qt.rgba(root.fg.r, root.fg.g, root.fg.b, 0.25)
                }
            }

            // zone currently being filled
            Rectangle {
                id: panel
                visible: root.mode === "assist" && root.assistZone !== null
                x: root.assistZone ? root.assistZone.x : 0
                y: root.assistZone ? root.assistZone.y : 0
                width: root.assistZone ? root.assistZone.width : 0
                height: root.assistZone ? root.assistZone.height : 0
                radius: 12
                color: Qt.rgba(root.bg.r, root.bg.g, root.bg.b, 0.92)
                border.width: 2
                border.color: root.hl
                Behavior on x { NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }
                Behavior on y { NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }
                Behavior on width { NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }
                Behavior on height { NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }

                MouseArea { anchors.fill: parent }   // swallow clicks on the panel itself

                GridView {
                    id: grid
                    // sized to its content and centred in the zone
                    readonly property real availW: panel.width - 28
                    readonly property real availH: panel.height - 28
                    readonly property var fit: root.fitGrid(root.assistModel.length, availW, availH)
                    readonly property int cols: fit.cols
                    readonly property int rows: Math.ceil(root.assistModel.length / cols)
                    anchors.centerIn: parent
                    width: cols * cellWidth
                    height: Math.min(availH, rows * cellHeight)
                    interactive: rows * cellHeight > availH
                    clip: true
                    model: root.assistModel
                    cellWidth: fit.w
                    cellHeight: fit.h

                    delegate: Item {
                        width: grid.cellWidth
                        height: grid.cellHeight

                        Rectangle {
                            anchors.fill: parent
                            anchors.margins: 5
                            radius: 10
                            color: cardMouse.containsMouse
                                   ? Qt.rgba(root.hl.r, root.hl.g, root.hl.b, 0.25)
                                   : Qt.rgba(root.fg.r, root.fg.g, root.fg.b, 0.06)
                            border.width: cardMouse.containsMouse ? 2 : 1
                            border.color: cardMouse.containsMouse ? root.hl : Qt.rgba(root.fg.r, root.fg.g, root.fg.b, 0.15)

                            Item {
                                id: thumbArea
                                anchors { left: parent.left; right: parent.right; top: parent.top; bottom: label.top; margins: 8; bottomMargin: 4 }

                                // fallback if thumbnails aren't available
                                Kirigami.Icon {
                                    anchors.centerIn: parent
                                    width: Math.min(64, parent.height * 0.6)
                                    height: width
                                    source: modelData.icon
                                    opacity: 0.55
                                }

                                WindowThumbnail {
                                    anchors.fill: parent
                                    wId: modelData.internalId
                                }
                            }

                            Row {
                                id: label
                                anchors { left: parent.left; right: parent.right; bottom: parent.bottom; margins: 8 }
                                height: 26
                                spacing: 6
                                Kirigami.Icon {
                                    width: 22; height: 22
                                    anchors.verticalCenter: parent.verticalCenter
                                    source: modelData.icon
                                }
                                Text {
                                    width: parent.width - 28
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: modelData.caption
                                    font.weight: Font.DemiBold
                                    color: root.fg
                                    elide: Text.ElideRight
                                    font.pointSize: Kirigami.Theme.defaultFont.pointSize
                                }
                            }

                            MouseArea {
                                id: cardMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                acceptedButtons: Qt.LeftButton | Qt.MiddleButton
                                cursorShape: Qt.PointingHandCursor
                                onClicked: (mouse) => {
                                    if (mouse.button === Qt.MiddleButton) root.assistClose(modelData);
                                    else root.assistPick(modelData);
                                }
                            }

                            // close button, shown while hovering the card
                            Rectangle {
                                id: closeBtn
                                visible: root.cfg.closeFromAssist && (cardMouse.containsMouse || closeMouse.containsMouse)
                                anchors { top: parent.top; right: parent.right; margins: 10 }
                                width: 30; height: 30; radius: 15
                                color: closeMouse.containsMouse ? "#da4453" : Qt.rgba(root.bg.r, root.bg.g, root.bg.b, 0.9)
                                border.width: 1
                                border.color: closeMouse.containsMouse ? "#da4453" : Qt.rgba(root.fg.r, root.fg.g, root.fg.b, 0.3)
                                Kirigami.Icon {
                                    anchors.centerIn: parent
                                    width: 16; height: 16
                                    source: "window-close-symbolic"
                                    color: "white"
                                    isMask: true
                                }
                                MouseArea {
                                    id: closeMouse
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: root.assistClose(modelData)
                                }
                            }
                        }
                    }
                }
            }

            // Meta+Z: zone preview + clickable strip
            Rectangle {
                readonly property var r: (root.mode === "picker" && pickStrip.hoverLayout >= 0)
                                         ? root.zonePx(root.layouts[pickStrip.hoverLayout], pickStrip.hoverZone, root.pickerOutput) : null
                visible: r !== null
                x: r ? r.x - root.asGeo.x : 0
                y: r ? r.y - root.asGeo.y : 0
                width: r ? r.width : 0
                height: r ? r.height : 0
                radius: 10
                color: Qt.rgba(root.hl.r, root.hl.g, root.hl.b, 0.22)
                border.width: 2
                border.color: root.hl
            }

            LayoutStrip {
                id: pickStrip
                layouts: root.layouts
                tileW: root.stripTile[0]
                tileH: root.stripTile[1]
                visible: root.mode === "picker"
                interactive: true
                anchors.horizontalCenter: parent.horizontalCenter
                y: 12
                onPicked: (layout, zone) => root.pickerPicked(layout, zone)
            }
        }
    }
}
