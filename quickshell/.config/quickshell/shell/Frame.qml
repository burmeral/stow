// ~/.config/quickshell/shell/Frame.qml

import Quickshell
import Quickshell.Wayland
import QtQuick

Scope {
    id: root

    property color color: "#000000"
    property int radius: 16
    property int topPx: 3
    property int bottomPx: 3
    property int leftPx: 0
    property int rightPx: 0
    property bool reserveSpace: true    

    Variants {
        model: Quickshell.screens

        Scope {
            id: scr
            required property var modelData

            PanelWindow {
                screen: scr.modelData
                anchors { top: true; bottom: true; left: true; right: true }
                exclusionMode: ExclusionMode.Ignore
                WlrLayershell.layer: WlrLayer.Top
                WlrLayershell.namespace: "frame"
                color: "transparent"
                mask: Region {}

                FrameShape {
                    anchors.fill: parent
                    color: root.color
                    radius: root.radius
                    topPx: root.topPx
                    bottomPx: root.bottomPx
                    leftPx: root.leftPx
                    rightPx: root.rightPx
                }
            }

            Variants {
                model: root.reserveSpace ? ["top", "bottom", "left", "right"] : []

                PanelWindow {
                    id: strip
                    required property string modelData

                    readonly property bool horizontal: modelData === "top" || modelData === "bottom"
                    readonly property int size: modelData === "top" ? root.topPx
                        : modelData === "bottom" ? root.bottomPx
                        : modelData === "left" ? root.leftPx
                        : root.rightPx

                    screen: scr.modelData
                    visible: size > 0
                    anchors {
                        top: modelData !== "bottom"
                        bottom: modelData !== "top"
                        left: modelData !== "right"
                        right: modelData !== "left"
                    }
                    implicitWidth: horizontal ? 0 : size
                    implicitHeight: horizontal ? size : 0
                    exclusiveZone: size
                    WlrLayershell.layer: WlrLayer.Bottom
                    WlrLayershell.namespace: "frame-reserve-" + modelData
                    color: "transparent"
                    mask: Region {}
                }
            }
        }
    }
}
