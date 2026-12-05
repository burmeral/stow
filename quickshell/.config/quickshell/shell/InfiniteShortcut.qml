// ~/.config/quickshell/shell/InfiniteShortcut.qml

// Canvas shortcut icon
// Position and size are in grid cells, so it pans and zooms with the dots and sits on them. 
// Drag to move (it snaps to the grid and is saved)
// Double-click to open

import QtQuick

Item {
    id: slot

    property int slotIndex: 0
    property var entry: null          // { label, x, y, w, h, icon, open | cmd }, or null = unused slot
    property real cell: 10            // screen px per grid cell (already includes the zoom)
    property real originX: 0          // where canvas (0,0) is, in this window's pixels
    property real originY: 0
    property color ink: "#888888"
    property string home: ""
    property string fallbackIcon: ""  // used when the entry has no "icon"
    property real defaultCells: 2     // size in grid cells when the entry has no "w" / "h"

    // label look
    property string labelFont: ""
    property int labelWeight: Font.Medium
    property real labelPx: 12
    property color labelColor: "#ffffff"
    property color labelOutline: "transparent"

    signal activated(var entry)
    signal moved(int slotIndex, int nx, int ny)   // new place in grid cells, after a drag

    // while dragging
    property real dragDx: 0
    property real dragDy: 0
    property bool dragging: false

    visible: entry !== null
    x: entry ? originX + entry.x * cell + dragDx : 0
    y: entry ? originY + entry.y * cell + dragDy : 0
    width: entry ? (entry.w || defaultCells) * cell : 0
    height: entry ? (entry.h || defaultCells) * cell : 0
    z: dragging ? 10 : 0

    function expand(p) {
        return (p && p.indexOf("~") === 0) ? home + p.substring(1) : p
    }

    readonly property string iconPath: (entry && entry.icon) ? entry.icon : fallbackIcon

    // your drawing
    Image {
        id: img
        anchors.fill: parent
        source: slot.iconPath ? "file://" + slot.expand(slot.iconPath) : ""
        fillMode: Image.PreserveAspectFit
        smooth: true
        mipmap: true
        asynchronous: true
        visible: status === Image.Ready
        opacity: slot.dragging ? 0.8 : 1
    }

    // placeholder while there is no drawing (or it did not load)
    Rectangle {
        anchors.fill: parent
        visible: img.status !== Image.Ready
        color: "transparent"
        radius: Math.min(width, height) * 0.12
        border.width: Math.max(1, slot.cell * 0.25)
        border.color: slot.ink
    }

    Rectangle {
        anchors.fill: parent
        radius: Math.min(width, height) * 0.12
        color: slot.ink
        opacity: area.containsMouse && !slot.dragging ? 0.14 : 0
    }

    Text {
        visible: !!(slot.entry && slot.entry.label) && slot.labelPx >= 6
        text: slot.entry ? (slot.entry.label || "") : ""
        width: Math.max(slot.width * 1.6, slot.labelPx * 4)
        wrapMode: Text.Wrap
        maximumLineCount: 2
        elide: Text.ElideRight
        horizontalAlignment: Text.AlignHCenter
        color: slot.labelColor
        style: slot.labelOutline.a > 0 ? Text.Outline : Text.Normal     // transparent outline = plain text
        styleColor: slot.labelOutline
        font.family: slot.labelFont
        font.weight: slot.labelWeight
        font.pixelSize: slot.labelPx
        anchors.top: parent.bottom
        anchors.topMargin: slot.labelPx * 0.3
        anchors.horizontalCenter: parent.horizontalCenter
    }

    MouseArea {
        id: area
        anchors.fill: parent
        hoverEnabled: true
        acceptedButtons: Qt.LeftButton

        property real pressX: 0
        property real pressY: 0
        property bool pastThreshold: false

        onPressed: function(m) {
            pressX = m.x
            pressY = m.y
            pastThreshold = false
        }

        // The icon moves under the pointer while it is dragged, so each move is measured against the point that
        // was pressed (in the icon's own coordinates) and added up.
        onPositionChanged: function(m) {
            if (!pressed) return
            const dx = m.x - pressX
            const dy = m.y - pressY
            if (!pastThreshold && Math.abs(dx) + Math.abs(dy) < 6) return
            pastThreshold = true
            slot.dragging = true
            slot.dragDx += dx
            slot.dragDy += dy
        }

        onReleased: {
            if (slot.dragging && slot.entry && slot.cell > 0) {
                const nx = Math.round(slot.entry.x + slot.dragDx / slot.cell)
                const ny = Math.round(slot.entry.y + slot.dragDy / slot.cell)
                slot.moved(slot.slotIndex, nx, ny)
            }
            slot.dragging = false
            slot.dragDx = 0
            slot.dragDy = 0
        }

        onDoubleClicked: {
            if (!pastThreshold) slot.activated(slot.entry)
        }
    }
}
