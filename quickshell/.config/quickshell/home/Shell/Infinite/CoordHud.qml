// ~/.config/quickshell/shell/CoordHud.qml

import QtQuick
import Shell.UI

Item {
    id: hud

    property real dens: 6               // pixels per millimetre of the screen it is on
    property real coordX: 0             // the middle of the screen, from home, in `unit`
    property real coordY: 0
    property real zoom: 1
    property string unit: "cells"       // "cells" or "mm"
    property real fx: 0.9               // where it sits: its middle, as a fraction of the screen
    property real fy: 0.07
    property bool dragging: false
    signal dropped(real fx, real fy)

    readonly property real pad: Theme.paddingMm * dens
    readonly property real textPx: Theme.textMm * dens

    function fmt(v) {
        const r = Math.round(v * 10) / 10
        return (r < 0 ? "\u2212" : "+") + Math.abs(r).toFixed(1)
    }

    // as wide as the widest it can get, so the numbers changing never make it jump around
    TextMetrics {
        id: widest
        font.family: Theme.fontFamily
        font.weight: Theme.fontWeight
        font.pixelSize: hud.textPx
        text: "X \u2212000.0    Y \u2212000.0"
    }

    width: Math.ceil(widest.width + 2 * pad)
    height: Math.ceil(line1.implicitHeight + line2.implicitHeight + 2 * pad + textPx * 0.25)

    Squircle {
        anchors.fill: parent
        color: Qt.rgba(Theme.background.r, Theme.background.g, Theme.background.b, Theme.panelOpacity)
        borderColor: Theme.faint
        borderWidth: 1
        radius: Theme.cornerMm * hud.dens
        exponent: Theme.squircleExponent
    }

    Column {
        anchors.centerIn: parent
        spacing: hud.textPx * 0.25

        Text {
            id: line1
            anchors.horizontalCenter: parent.horizontalCenter
            text: "X " + hud.fmt(hud.coordX) + "    Y " + hud.fmt(hud.coordY)
            color: Theme.foreground
            font.family: Theme.fontFamily
            font.weight: Theme.fontWeight
            font.pixelSize: hud.textPx
        }

        Text {
            id: line2
            anchors.horizontalCenter: parent.horizontalCenter
            text: Math.round(hud.zoom * 100) + "%  \u00B7  " + hud.unit + " from home"
            color: Theme.muted
            font.family: Theme.fontFamily
            font.weight: Theme.fontWeight
            font.pixelSize: hud.textPx * 0.8
        }
    }

    function place() {
        if (dragging || !parent || parent.width <= 0 || parent.height <= 0) return
        x = Math.max(0, Math.min(parent.width - width, fx * parent.width - width / 2))
        y = Math.max(0, Math.min(parent.height - height, fy * parent.height - height / 2))
    }
    onFxChanged: place()
    onFyChanged: place()
    onWidthChanged: place()
    onHeightChanged: place()
    Component.onCompleted: place()
    Connections {
        target: hud.parent
        function onWidthChanged() { hud.place() }
        function onHeightChanged() { hud.place() }
    }

    MouseArea {
        anchors.fill: parent
        drag.target: hud
        drag.axis: Drag.XAndYAxis
        drag.minimumX: 0
        drag.maximumX: hud.parent ? Math.max(0, hud.parent.width - hud.width) : 0
        drag.minimumY: 0
        drag.maximumY: hud.parent ? Math.max(0, hud.parent.height - hud.height) : 0
        cursorShape: pressed ? Qt.ClosedHandCursor : Qt.OpenHandCursor

        onPressed: hud.dragging = true
        onReleased: {
            hud.dragging = false
            if (hud.parent && hud.parent.width > 0 && hud.parent.height > 0)
                hud.dropped((hud.x + hud.width / 2) / hud.parent.width, (hud.y + hud.height / 2) / hud.parent.height)
        }
    }
}
