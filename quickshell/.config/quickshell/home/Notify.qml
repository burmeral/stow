// Notify.qml

import Quickshell
import Quickshell.Services.Notifications
import QtQuick

Scope {
  NotificationServer {
    id: server
    bodySupported: true
    actionsSupported: true
    imageSupported: true
    onNotification: n => { n.tracked = true }
  }

  PanelWindow {
    anchors { top: true; right: true }
    margins { top: 10; right: 10 }
    exclusionMode: ExclusionMode.Ignore
    implicitWidth: 360
    implicitHeight: col.implicitHeight
    color: "transparent"
    visible: server.trackedNotifications.values.length > 0

    Column {
      id: col
      spacing: 8
      Repeater {
        model: server.trackedNotifications
        Rectangle {
          required property var modelData
          width: 360
          height: txt.implicitHeight + 20
          radius: 10
          color: "#222"
          Text {
            id: txt
            anchors { fill: parent; margins: 10 }
            color: "white"
            wrapMode: Text.Wrap
            text: modelData.summary + "\n" + modelData.body
          }
          MouseArea { anchors.fill: parent; onClicked: modelData.dismiss() }
          Timer {
            interval: 5000
            running: true
            onTriggered: modelData.expire()
          }
        }
      }
    }
  }
}
