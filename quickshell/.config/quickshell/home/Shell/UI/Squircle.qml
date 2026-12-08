// ~/.config/quickshell/shell/Squircle.qml

//   Squircle { width: 200; height: 60; color: Theme.background; radius: 20; exponent: 5 }

import QtQuick
import QtQuick.Shapes

Item {
    id: root

    property color color: "#000000"
    property color borderColor: "transparent"
    property real borderWidth: 0
    property real radius: 12          // the size of each corner
    property real exponent: 5         // higher = squarer

    function outline(w, h, r, n) {
        const rr = Math.max(0, Math.min(r, w / 2, h / 2))
        const pts = []
        const steps = 18
        const corners = [
            { cx: w - rr, cy: rr,     a0: -90 },     // top right
            { cx: w - rr, cy: h - rr, a0: 0 },       // bottom right
            { cx: rr,     cy: h - rr, a0: 90 },      // bottom left
            { cx: rr,     cy: rr,     a0: 180 }      // top left
        ]
        for (let c = 0; c < corners.length; c++) {
            for (let i = 0; i <= steps; i++) {
                const t = (corners[c].a0 + 90 * i / steps) * Math.PI / 180
                const ct = Math.cos(t), st = Math.sin(t)
                pts.push(Qt.point(
                    corners[c].cx + rr * Math.sign(ct) * Math.pow(Math.abs(ct), 2 / n),
                    corners[c].cy + rr * Math.sign(st) * Math.pow(Math.abs(st), 2 / n)))
            }
        }
        return pts
    }

    readonly property var points: outline(width, height, radius, exponent)

    Shape {
        anchors.fill: parent
        preferredRendererType: Shape.CurveRenderer

        ShapePath {
            fillColor: root.color
            strokeColor: root.borderWidth > 0 ? root.borderColor : "transparent"
            strokeWidth: root.borderWidth > 0 ? root.borderWidth : -1     // -1 = no outline at all
            PathPolyline { path: root.points }
        }
    }
}
