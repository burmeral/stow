// ~/.config/quickshell/InfiniteGrid.qml

// The grid is defined in millimetres, so it has the same physical size on any resolution / aspect ratio.
// This file is the ONLY place mm becomes pixels: it publishes the step (in canvas px) per monitor to
// $XDG_RUNTIME_DIR/hypr-infinite/grid, and infinite.lua snaps windows to exactly that number.

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland

Scope {
    id: root

    // ---- look (physical units) ----
    property real gridMm: 5.0             // one step between dots (see the note about 0.5 mm)
    property real dotMm: 0.35             // dot diameter at 100 % zoom

    //   cycle with  qs ipc call grid cycle | prev | style <name> 
    //   dots    no paper: your wallpaper shows, dots in the inverse of its colour
    //   white   plain white paper (your screen shader softens it), soft grey dots
    //   black   full black paper
    //   wallust paper + dots from your wallust palette (skipped while the wallust file is missing)

    readonly property var styleNames: ["dots", "white", "black", "wallust"]
    property int styleIdx: 2
    readonly property string styleName: styleNames[styleIdx]

    property string wallustFile: Quickshell.env("HOME") + "/.cache/wallust/infinite-grid.conf"
    property color wuBg: "#101014"
    property color wuFg: "#d0d0d8"
    property bool wuValid: false

    // "dots" mode: the colour the wallpaper is assumed to have (wallust's background when available)
    property color wallpaperFallback: "#101014"
    readonly property color wallpaperRef: wuValid ? wuBg : wallpaperFallback

    function lum(c) { return 0.2126 * c.r + 0.7152 * c.g + 0.0722 * c.b }

    // A layer-shell window cannot blend with what is under it (the compositor only alpha-composites), so the
    // inversion is of the reference colour: its inverse, pushed to black/white when that would be low-contrast.
    function invertInk(ref) {
        let inv = Qt.rgba(1 - ref.r, 1 - ref.g, 1 - ref.b, 1)
        if (Math.abs(lum(inv) - lum(ref)) < 0.4)
            inv = lum(ref) < 0.5 ? Qt.rgba(1, 1, 1, 1) : Qt.rgba(0, 0, 0, 1)
        return Qt.rgba(inv.r, inv.g, inv.b, 0.85)
    }

    readonly property color paperColor:
        styleName === "dots" ? "transparent"
        : styleName === "white" ? "#ffffff"
        : styleName === "black" ? "#000000"
        : wuBg

    readonly property color inkColor:
        styleName === "dots" ? invertInk(wallpaperRef)
        : styleName === "white" ? "#b8b8c2"
        : styleName === "black" ? "#3f3f48"
        : Qt.tint(wuBg, Qt.rgba(wuFg.r, wuFg.g, wuFg.b, 0.35))

    function cycleStyle(step) {
        const n = styleNames.length
        let i = styleIdx
        for (let k = 0; k < n; k++) {
            i = (i + step + n) % n
            if (styleNames[i] !== "wallust" || wuValid) break
        }
        styleIdx = i
        return styleName
    }

    function setStyle(name) {
        const i = styleNames.indexOf(name)
        if (i < 0) return "unknown style: " + name
        if (name === "wallust" && !wuValid) return "wallust file not found: " + wallustFile
        styleIdx = i
        return styleName
    }

    function parseWallust(text) {
        let ok = false
        const lines = text.split("\n")
        for (let i = 0; i < lines.length; i++) {
            const m = lines[i].match(/^\s*(\w+)\s*=\s*(#?[0-9a-fA-F]{6,8})\s*$/)
            if (!m) continue
            if (m[1] === "background") { root.wuBg = m[2]; ok = true }
            else if (m[1] === "foreground") { root.wuFg = m[2] }
        }
        root.wuValid = ok
    }

    FileView {
        id: wuFile
        path: root.wallustFile
        printErrors: false                    // no log spam while the file does not exist yet
        onLoaded: root.parseWallust(text())
        onLoadFailed: root.wuValid = false
    }

    // wallust rewrites the file whenever you change wallpaper; re-read it now and then
    Timer {
        interval: 1000
        running: true
        repeat: true
        onTriggered: wuFile.reload()
    }

    property real minGapPx: 14            // zoomed far out: draw every Nth dot so they never turn into a haze
    // px per mm for a screen whose reported size is wrong (measure a ruler against it): { "eDP-1": 6.1 }
    property var densityOverride: ({})

    property bool showGrid: true              // flip with:  qs ipc call grid toggle
    property bool hideRevealsWallpaper: true  // hiding removes the whole layer, so your normal wallpaper shows.
                                              // false: only the dots hide and the paper colour stays
    property bool onlyWhenOn: false           // true: dots only while Infinite Desktop is on
    property bool canvasOn: false             // read from the view file

    // Hiding the grid also switches snapping off
    readonly property bool gridActive: showGrid && (!onlyWhenOn || canvasOn)

    property real z: 1
    property real ox: 0
    property real oy: 0
    readonly property string dir: Quickshell.env("XDG_RUNTIME_DIR") + "/hypr-infinite"

    function density(sc) {
        return root.densityOverride[sc.name] || sc.logicalPixelDensity   // logical (scaled) px per mm
    }

    function parseView(text) {
        const lines = text.split("\n")
        for (let i = 0; i < lines.length; i++) {
            const m = lines[i].match(/^(\w+)=(.*)$/)
            if (!m) continue
            const v = parseFloat(m[2])
            if (m[1] === "ws") root.ws = parseInt(m[2]) || 0
            else if (m[1] === "on") root.canvasOn = v === 1
            else if (m[1] === "z") root.z = v
            else if (m[1] === "ox") root.ox = v
            else if (m[1] === "oy") root.oy = v
        }
    }

    FileView {
        id: view
        path: root.dir + "/view"
        onLoaded: root.parseView(text())
    }

    // The module replaces the file with a rename on every write, which file watchers can lose track of, so
    // just re-read the tiny file every frame instead
    Timer {
        interval: 16
        running: true
        repeat: true
        onTriggered: view.reload()
    }

    // ---- publish the step per monitor for the snapping (empty while the grid is hidden) ----
    property bool pending: false
    Process {
        id: writer
        onRunningChanged: if (!running && root.pending) { root.pending = false; root.publishGrid() }
    }

    function publishGrid() {
        if (writer.running) { root.pending = true; return }
        let out = ""
        if (root.gridActive) {
            for (let i = 0; i < Quickshell.screens.length; i++) {
                const sc = Quickshell.screens[i]
                out += sc.name + " " + (root.gridMm * root.density(sc)).toFixed(4) + "\n"
            }
        }
        const path = root.dir + "/grid"
        writer.command = ["sh", "-c",
            'mkdir -p "$(dirname "$2")" && printf "%s" "$1" > "$2.tmp" && mv "$2.tmp" "$2"',
            "sh", out, path]
        writer.running = true
    }

    Component.onCompleted: publishGrid()
    onGridMmChanged: publishGrid()
    onDensityOverrideChanged: publishGrid()
    onGridActiveChanged: publishGrid()

    // qs ipc call grid toggle | show | hide
    IpcHandler {
        target: "grid"
        function toggle(): void { root.showGrid = !root.showGrid }
        function show(): void { root.showGrid = true }
        function hide(): void { root.showGrid = false }
        function cycle(): string { return root.cycleStyle(1) }
        function prev(): string { return root.cycleStyle(-1) }
        function style(name: string): string { return root.setStyle(name) }
    }

    // qs -c shell ipc call shortcuts add ~/PATH "Shortcut Name"
    IpcHandler {
        target: "shortcuts"
        function add(open: string, label: string): string { return root.addShortcut(open, label) }
        function addAt(open: string, label: string, x: real, y: real): string { return root.addShortcut(open, label, x, y) }
        function remove(label: string): string { return root.removeShortcut(label) }
        function status(): string { return root.shortcutStatus() }
    }
    Connections {
        target: Quickshell
        function onScreensChanged() { root.publishGrid() }
    }

    property string labelFont: "SF Pro Text"       
    property int labelWeight: Font.Medium
    property real labelMm: 3                       // text size in millimetres (scales with zoom)
    property bool labelAuto: true                  // white text, switching to dark text on a light paper
    property color labelColor: "#ffffff"           // used when labelAuto is false
    property color labelOutline: "#1ADEDDDA"       
    property real defaultSize: 4                   // icon size in grid cells (2 = 10 mm at gridMm 5); "w"/"h" override it
    readonly property bool paperIsLight: paperColor.a > 0.5 && lum(paperColor) > 0.6
    readonly property color labelColorUsed: labelAuto ? (paperIsLight ? "#111111" : "#ffffff") : labelColor

    // used by any shortcut that has no icon of its own 
    property string defaultIcon: Quickshell.env("HOME") + "/.config/infinite/icons/folder.png"

    property int ws: 0                   
    readonly property string home: Quickshell.env("HOME")
    property string shortcutsFile: home + "/.config/infinite/shortcuts.json"
    property var shortcuts: ({})
    property string lastShortcutsText: ""
    property bool shortcutsLoaded: false
    property string shortcutsError: ""
    property bool scBusy: false           
    property bool scDirty: false
    readonly property var wsShortcuts: shortcuts[String(ws)] || []

    function shortcutAt(i) {
        const l = root.wsShortcuts
        return i < l.length ? l[i] : null
    }

    function expand(p) {
        return (p && p.indexOf("~") === 0) ? root.home + p.substring(1) : p
    }

    function parseShortcuts(text) {
        if (text === root.lastShortcutsText) return
        root.lastShortcutsText = text
        try {
            root.shortcuts = JSON.parse(text)
            root.shortcutsLoaded = true
            root.shortcutsError = ""
        } catch (e) {
            root.shortcutsError = "" + e
            console.warn("InfiniteGrid: shortcuts.json is not valid JSON: " + e)
        }
    }

    FileView {
        id: scFile
        path: root.shortcutsFile
        printErrors: false                // fine while you have not made the file yet
        onLoaded: root.parseShortcuts(text())
        onLoadFailed: root.shortcutsLoaded = false
    }
    Timer {
        interval: 1000
        running: true
        repeat: true
        // edit the file, see the change within a second (not while we are saving it ourselves)
        onTriggered: if (!root.scBusy) scFile.reload()
    }
    Timer {
        id: busyTimer
        interval: 1500
        onTriggered: root.scBusy = false
    }

    // ---- changing the shortcuts from here (drag, add, remove) writes the same json file ----
    Process {
        id: scWriter
        onRunningChanged: if (!running && root.scDirty) { root.scDirty = false; root.saveShortcuts() }
    }

    function saveShortcuts() {
        if (scWriter.running) { root.scDirty = true; return }
        const text = JSON.stringify(root.shortcuts, null, 2) + "\n"
        root.lastShortcutsText = text
        root.scBusy = true
        busyTimer.restart()
        scWriter.command = ["sh", "-c",
            'mkdir -p "$(dirname "$2")" && printf "%s" "$1" > "$2.tmp" && mv "$2.tmp" "$2"',
            "sh", text, root.shortcutsFile]
        scWriter.running = true
    }

    // run a change on a copy of this workspace's list, then keep and save the result
    function updateShortcuts(change) {
        const all = JSON.parse(JSON.stringify(root.shortcuts))
        const key = String(root.ws)
        if (!all[key]) all[key] = []
        const result = change(all[key])
        root.shortcuts = all
        root.saveShortcuts()
        return result
    }

    function moveShortcut(i, nx, ny) {
        root.updateShortcuts(function(list) {
            if (!list[i]) return
            list[i].x = nx
            list[i].y = ny
        })
    }

    // x, y in grid cells; leave them out to drop it in the middle of the first screen's current view
    function addShortcut(open, label, x, y) {
        const w = root.defaultSize, h = root.defaultSize
        if (root.ws <= 0) return "no workspace yet: turn Infinite Desktop on once, or check publish_view"
        const name = label || (open.replace(/\/+$/, "").split("/").pop() || open)
        return root.updateShortcuts(function(list) {
            let px = x, py = y
            if (px === undefined || isNaN(px) || py === undefined || isNaN(py)) {
                const sc = Quickshell.screens[0]
                const cell = root.gridMm * root.density(sc) * root.z
                px = Math.round((sc.width / 2 - (root.ox - sc.x)) / cell - w / 2)
                py = Math.round((sc.height / 2 - (root.oy - sc.y)) / cell - h / 2)
                // do not land exactly on top of one that is already there
                let guard = 0
                while (guard++ < 50 && list.some(function(e) { return Math.abs(e.x - px) < 2 && Math.abs(e.y - py) < 2 })) px += w + 2
            }
            list.push({ label: name, x: Math.round(px), y: Math.round(py), open: open })
            return "added \"" + name + "\" on workspace " + root.ws + " at " + Math.round(px) + "," + Math.round(py)
        })
    }

    function removeShortcut(label) {
        return root.updateShortcuts(function(list) {
            const i = list.findIndex(function(e) { return e.label === label })
            if (i < 0) return "no shortcut called \"" + label + "\" on workspace " + root.ws
            list.splice(i, 1)
            return "removed \"" + label + "\""
        })
    }

    function shortcutStatus() {
        return "file=" + root.shortcutsFile
            + " loaded=" + root.shortcutsLoaded
            + " error=" + (root.shortcutsError || "none")
            + " | view: ws=" + root.ws + " canvasOn=" + root.canvasOn
            + " | entries on this workspace=" + root.wsShortcuts.length
            + " | workspaces in file=[" + Object.keys(root.shortcuts).join(",") + "]"
            + " | label font=" + root.labelFont
    }

    Process { id: launcher }

    function launch(e) {
        if (!e) return
        if (e.cmd) launcher.command = ["sh", "-c", e.cmd]
        else if (e.open) launcher.command = ["xdg-open", root.expand(e.open)]
        else return
        launcher.running = true
    }

    // ---- one background window per screen ----
    Variants {
        model: Quickshell.screens

        PanelWindow {
            id: win
            required property var modelData
            screen: modelData

            // grid hidden = the layer is gone and your normal background is back
            visible: root.gridActive || !root.hideRevealsWallpaper
            onVisibleChanged: if (visible) dots.requestPaint()

            color: root.paperColor
            exclusionMode: ExclusionMode.Ignore
            // Bottom, not Background: a wallpaper daemon draws on Background and could cover us ("dots" mode)
            WlrLayershell.layer: WlrLayer.Bottom
            WlrLayershell.namespace: "infinite-grid"
            anchors { top: true; bottom: true; left: true; right: true }
            // click-through everywhere except on the shortcut icons
            mask: Region {
                Region { item: sc0 }
                Region { item: sc1 }
                Region { item: sc2 }
                Region { item: sc3 }
                Region { item: sc4 }
                Region { item: sc5 }
                Region { item: sc6 }
                Region { item: sc7 }
                Region { item: sc8 }
                Region { item: sc9 }
                Region { item: sc10 }
                Region { item: sc11 }
            }

            readonly property real dens: root.density(modelData)
            readonly property real sp: root.gridMm * dens * root.z     // screen px per step
            readonly property int lod: Math.max(1, Math.ceil(root.minGapPx / Math.max(sp, 0.01)))
            readonly property real step: sp * lod                      // screen px between DRAWN dots
            readonly property real r: Math.max(0.9, root.dotMm * dens * root.z / 2)

            function wrap(a, b) { return ((a % b) + b) % b }

            Canvas {
                id: dots
                visible: root.gridActive
                // Drawn once per zoom change; panning only moves this item (cheap).
                // The lattice is anchored at the canvas origin (ox, oy), the same point infinite.lua snaps to.
                width: win.width + win.step
                height: win.height + win.step
                x: win.wrap(root.ox - win.modelData.x, win.step) - win.step
                y: win.wrap(root.oy - win.modelData.y, win.step) - win.step

                property real stepV: win.step
                property real rV: win.r
                property color inkV: root.inkColor
                onStepVChanged: requestPaint()
                onRVChanged: requestPaint()
                onInkVChanged: requestPaint()
                onWidthChanged: requestPaint()
                onHeightChanged: requestPaint()

                onPaint: {
                    const ctx = getContext("2d")
                    ctx.reset()
                    const s = win.step, r = win.r
                    if (s < 2) return
                    const cols = Math.ceil(width / s) + 1
                    const rows = Math.ceil(height / s) + 1
                    ctx.fillStyle = root.inkColor
                    ctx.beginPath()
                    for (let j = 0; j < rows; j++) {
                        for (let i = 0; i < cols; i++) {
                            ctx.moveTo(i * s + r, j * s)
                            ctx.arc(i * s, j * s, r, 0, 2 * Math.PI)
                        }
                    }
                    ctx.fill()
                }
            }

            // ---- shortcuts of this workspace (up to 12) ----
            InfiniteShortcut {
                id: sc0
                slotIndex: 0
                entry: root.shortcutAt(0)
                cell: win.sp
                originX: root.ox - win.modelData.x
                originY: root.oy - win.modelData.y
                ink: root.inkColor
                home: root.home
                fallbackIcon: root.defaultIcon
                labelFont: root.labelFont
                labelWeight: root.labelWeight
                labelPx: root.labelMm * win.dens * root.z
                labelColor: root.labelColorUsed
                labelOutline: root.labelOutline
                defaultCells: root.defaultSize
                onActivated: function(e) { root.launch(e) }
                onMoved: function(i, nx, ny) { root.moveShortcut(i, nx, ny) }
            }
            InfiniteShortcut {
                id: sc1
                slotIndex: 1
                entry: root.shortcutAt(1)
                cell: win.sp
                originX: root.ox - win.modelData.x
                originY: root.oy - win.modelData.y
                ink: root.inkColor
                home: root.home
                fallbackIcon: root.defaultIcon
                labelFont: root.labelFont
                labelWeight: root.labelWeight
                labelPx: root.labelMm * win.dens * root.z
                labelColor: root.labelColorUsed
                labelOutline: root.labelOutline
                defaultCells: root.defaultSize
                onActivated: function(e) { root.launch(e) }
                onMoved: function(i, nx, ny) { root.moveShortcut(i, nx, ny) }
            }
            InfiniteShortcut {
                id: sc2
                slotIndex: 2
                entry: root.shortcutAt(2)
                cell: win.sp
                originX: root.ox - win.modelData.x
                originY: root.oy - win.modelData.y
                ink: root.inkColor
                home: root.home
                fallbackIcon: root.defaultIcon
                labelFont: root.labelFont
                labelWeight: root.labelWeight
                labelPx: root.labelMm * win.dens * root.z
                labelColor: root.labelColorUsed
                labelOutline: root.labelOutline
                defaultCells: root.defaultSize
                onActivated: function(e) { root.launch(e) }
                onMoved: function(i, nx, ny) { root.moveShortcut(i, nx, ny) }
            }
            InfiniteShortcut {
                id: sc3
                slotIndex: 3
                entry: root.shortcutAt(3)
                cell: win.sp
                originX: root.ox - win.modelData.x
                originY: root.oy - win.modelData.y
                ink: root.inkColor
                home: root.home
                fallbackIcon: root.defaultIcon
                labelFont: root.labelFont
                labelWeight: root.labelWeight
                labelPx: root.labelMm * win.dens * root.z
                labelColor: root.labelColorUsed
                labelOutline: root.labelOutline
                defaultCells: root.defaultSize
                onActivated: function(e) { root.launch(e) }
                onMoved: function(i, nx, ny) { root.moveShortcut(i, nx, ny) }
            }
            InfiniteShortcut {
                id: sc4
                slotIndex: 4
                entry: root.shortcutAt(4)
                cell: win.sp
                originX: root.ox - win.modelData.x
                originY: root.oy - win.modelData.y
                ink: root.inkColor
                home: root.home
                fallbackIcon: root.defaultIcon
                labelFont: root.labelFont
                labelWeight: root.labelWeight
                labelPx: root.labelMm * win.dens * root.z
                labelColor: root.labelColorUsed
                labelOutline: root.labelOutline
                defaultCells: root.defaultSize
                onActivated: function(e) { root.launch(e) }
                onMoved: function(i, nx, ny) { root.moveShortcut(i, nx, ny) }
            }
            InfiniteShortcut {
                id: sc5
                slotIndex: 5
                entry: root.shortcutAt(5)
                cell: win.sp
                originX: root.ox - win.modelData.x
                originY: root.oy - win.modelData.y
                ink: root.inkColor
                home: root.home
                fallbackIcon: root.defaultIcon
                labelFont: root.labelFont
                labelWeight: root.labelWeight
                labelPx: root.labelMm * win.dens * root.z
                labelColor: root.labelColorUsed
                labelOutline: root.labelOutline
                defaultCells: root.defaultSize
                onActivated: function(e) { root.launch(e) }
                onMoved: function(i, nx, ny) { root.moveShortcut(i, nx, ny) }
            }
            InfiniteShortcut {
                id: sc6
                slotIndex: 6
                entry: root.shortcutAt(6)
                cell: win.sp
                originX: root.ox - win.modelData.x
                originY: root.oy - win.modelData.y
                ink: root.inkColor
                home: root.home
                fallbackIcon: root.defaultIcon
                labelFont: root.labelFont
                labelWeight: root.labelWeight
                labelPx: root.labelMm * win.dens * root.z
                labelColor: root.labelColorUsed
                labelOutline: root.labelOutline
                defaultCells: root.defaultSize
                onActivated: function(e) { root.launch(e) }
                onMoved: function(i, nx, ny) { root.moveShortcut(i, nx, ny) }
            }
            InfiniteShortcut {
                id: sc7
                slotIndex: 7
                entry: root.shortcutAt(7)
                cell: win.sp
                originX: root.ox - win.modelData.x
                originY: root.oy - win.modelData.y
                ink: root.inkColor
                home: root.home
                fallbackIcon: root.defaultIcon
                labelFont: root.labelFont
                labelWeight: root.labelWeight
                labelPx: root.labelMm * win.dens * root.z
                labelColor: root.labelColorUsed
                labelOutline: root.labelOutline
                defaultCells: root.defaultSize
                onActivated: function(e) { root.launch(e) }
                onMoved: function(i, nx, ny) { root.moveShortcut(i, nx, ny) }
            }
            InfiniteShortcut {
                id: sc8
                slotIndex: 8
                entry: root.shortcutAt(8)
                cell: win.sp
                originX: root.ox - win.modelData.x
                originY: root.oy - win.modelData.y
                ink: root.inkColor
                home: root.home
                fallbackIcon: root.defaultIcon
                labelFont: root.labelFont
                labelWeight: root.labelWeight
                labelPx: root.labelMm * win.dens * root.z
                labelColor: root.labelColorUsed
                labelOutline: root.labelOutline
                defaultCells: root.defaultSize
                onActivated: function(e) { root.launch(e) }
                onMoved: function(i, nx, ny) { root.moveShortcut(i, nx, ny) }
            }
            InfiniteShortcut {
                id: sc9
                slotIndex: 9
                entry: root.shortcutAt(9)
                cell: win.sp
                originX: root.ox - win.modelData.x
                originY: root.oy - win.modelData.y
                ink: root.inkColor
                home: root.home
                fallbackIcon: root.defaultIcon
                labelFont: root.labelFont
                labelWeight: root.labelWeight
                labelPx: root.labelMm * win.dens * root.z
                labelColor: root.labelColorUsed
                labelOutline: root.labelOutline
                defaultCells: root.defaultSize
                onActivated: function(e) { root.launch(e) }
                onMoved: function(i, nx, ny) { root.moveShortcut(i, nx, ny) }
            }
            InfiniteShortcut {
                id: sc10
                slotIndex: 10
                entry: root.shortcutAt(10)
                cell: win.sp
                originX: root.ox - win.modelData.x
                originY: root.oy - win.modelData.y
                ink: root.inkColor
                home: root.home
                fallbackIcon: root.defaultIcon
                labelFont: root.labelFont
                labelWeight: root.labelWeight
                labelPx: root.labelMm * win.dens * root.z
                labelColor: root.labelColorUsed
                labelOutline: root.labelOutline
                defaultCells: root.defaultSize
                onActivated: function(e) { root.launch(e) }
                onMoved: function(i, nx, ny) { root.moveShortcut(i, nx, ny) }
            }
            InfiniteShortcut {
                id: sc11
                slotIndex: 11
                entry: root.shortcutAt(11)
                cell: win.sp
                originX: root.ox - win.modelData.x
                originY: root.oy - win.modelData.y
                ink: root.inkColor
                home: root.home
                fallbackIcon: root.defaultIcon
                labelFont: root.labelFont
                labelWeight: root.labelWeight
                labelPx: root.labelMm * win.dens * root.z
                labelColor: root.labelColorUsed
                labelOutline: root.labelOutline
                defaultCells: root.defaultSize
                onActivated: function(e) { root.launch(e) }
                onMoved: function(i, nx, ny) { root.moveShortcut(i, nx, ny) }
            }
        }
    }
}
