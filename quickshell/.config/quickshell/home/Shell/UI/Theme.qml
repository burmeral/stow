// ~/.config/quickshell/shell/Theme.qml

pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

Singleton {
    id: root

    property string wallustFile: Quickshell.env("HOME") + "/.cache/wallust/infinite-grid.conf"
    property color background: "#101014"      
    property color foreground: "#d0d0d8"
    property bool loaded: false

    readonly property color muted: Qt.tint(background, Qt.rgba(foreground.r, foreground.g, foreground.b, 0.55))
    readonly property color faint: Qt.tint(background, Qt.rgba(foreground.r, foreground.g, foreground.b, 0.18))

    property string fontFamily: "SF Pro Text"  
    property int fontWeight: Font.Medium
    property real textMm: 2.6                   

    property real squircleExponent: 7          
    property real cornerMm: 3.2
    property real paddingMm: 2.2
    property real panelOpacity: 1.0 //0.92

    function parse(text) {
        let ok = false
        const lines = text.split("\n")
        for (let i = 0; i < lines.length; i++) {
            const m = lines[i].match(/^\s*(\w+)\s*=\s*(#?[0-9a-fA-F]{6,8})\s*$/)
            if (!m) continue
            if (m[1] === "background") { root.background = m[2]; ok = true }
            else if (m[1] === "foreground") { root.foreground = m[2] }
        }
        root.loaded = ok
    }

    FileView {
        path: root.wallustFile
        printErrors: false                      
        onLoaded: root.parse(text())
        onLoadFailed: root.loaded = false
        id: store
    }

    Timer {
        interval: 1000
        running: true
        repeat: true
        onTriggered: store.reload()
    }
}
