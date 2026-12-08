// ~/.config/quickshell/shell/FrameShape.qml

import QtQuick
import QtQuick.Shapes

Item {
    id: root

    property color color: "#000000"
    property real radius: 16
    property real topPx: 0
    property real bottomPx: 0
    property real leftPx: 0
    property real rightPx: 0

    // the see-through hole in the middle
    readonly property real hx: leftPx
    readonly property real hy: topPx
    readonly property real hw: Math.max(0, width - leftPx - rightPx)
    readonly property real hh: Math.max(0, height - topPx - bottomPx)
    // a corner can never be rounder than the hole is big
    readonly property real r: Math.max(0, Math.min(radius, hw / 2, hh / 2))

    Shape {
        anchors.fill: parent
        preferredRendererType: Shape.CurveRenderer

        ShapePath {
            fillColor: root.color
            strokeColor: "transparent"

            // the whole area, clockwise ...
            startX: 0
            startY: 0
            PathLine { x: root.width;  y: 0 }
            PathLine { x: root.width;  y: root.height }
            PathLine { x: 0;           y: root.height }
            PathLine { x: 0;           y: 0 }

            // ... minus the rounded hole, counter-clockwise (so it cancels out under the default fill rule)
            PathMove { x: root.hx + root.r; y: root.hy }
            PathArc  { x: root.hx;                  y: root.hy + root.r
                       radiusX: root.r; radiusY: root.r; direction: PathArc.Counterclockwise }
            PathLine { x: root.hx;                  y: root.hy + root.hh - root.r }
            PathArc  { x: root.hx + root.r;         y: root.hy + root.hh
                       radiusX: root.r; radiusY: root.r; direction: PathArc.Counterclockwise }
            PathLine { x: root.hx + root.hw - root.r; y: root.hy + root.hh }
            PathArc  { x: root.hx + root.hw;        y: root.hy + root.hh - root.r
                       radiusX: root.r; radiusY: root.r; direction: PathArc.Counterclockwise }
            PathLine { x: root.hx + root.hw;        y: root.hy + root.r }
            PathArc  { x: root.hx + root.hw - root.r; y: root.hy
                       radiusX: root.r; radiusY: root.r; direction: PathArc.Counterclockwise }
            PathLine { x: root.hx + root.r;         y: root.hy }
        }
    }
}
