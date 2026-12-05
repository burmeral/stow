import Quickshell
import Quickshell.Wayland
import QtQuick
import QtQuick.Shapes
import "./components"

PanelWindow {
    id: barWindow
    property int barWidth: 0  
    property int cornerRadius: 16
    property int borderThickness: 0
    property color barColor: "#000000"
    color: "transparent"
    anchors.top: true
    anchors.bottom: true
    anchors.right: true
    implicitWidth: borderThickness + barWidth + cornerRadius
    exclusiveZone: borderThickness + barWidth
    WlrLayershell.layer: WlrLayer.Top  

    Item {
	anchors.fill: parent

    	Rectangle {
    	    anchors.top: parent.top
    	    anchors.bottom: parent.bottom
    	    anchors.right: parent.right
    	    width: barWindow.barWidth
    	    color: barWindow.barColor
    	}
    
    	ConcaveCurves {
    	    anchors.top: parent.top
    	    anchors.right: parent.right
    	    anchors.rightMargin: barWindow.barWidth
    	    radius: barWindow.cornerRadius
    	    color: barWindow.barColor
    	    isTop: true
    	    mirrored: true
    	}
    
    	ConcaveCurves {
    	    anchors.bottom: parent.bottom
    	    anchors.right: parent.right
    	    anchors.rightMargin: barWindow.barWidth
    	    radius: barWindow.cornerRadius
    	    color: barWindow.barColor
    	    isTop: false
    	    mirrored: true
    	}
    }
}
