// Border.qml

import Quickshell
import Quickshell.Wayland
import QtQuick

Scope {
  id: root
  property int thickness: 3
  property color borderColor: "#000000"

  Variants {
      model: Quickshell.screens

      Item {
          id: screenRoot
          required property var modelData

          PanelWindow {
              screen: screenRoot.modelData
              anchors { top: true; left: true; right: true }
              implicitHeight: root.thickness
              exclusiveZone: root.thickness
              WlrLayershell.layer: WlrLayer.Bottom
              WlrLayershell.namespace: "quickshell-border-top"
              color: root.borderColor
         }

          PanelWindow {
              screen: screenRoot.modelData
              anchors { bottom: true; left: true; right: true }
              implicitHeight: root.thickness
              exclusiveZone: root.thickness
              WlrLayershell.layer: WlrLayer.Bottom
              WlrLayershell.namespace: "quickshell-border-bottom"
              color: root.borderColor
         }
      }
   }
}
