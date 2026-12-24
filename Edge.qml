import QtQuick
import Quickshell
import Quickshell.Wayland
import qs.Commons
import qs.Commons as Commons

// The right edge of the screen, one pixel wide, which reports when the pointer
// is held against it. Used by the optional edge gesture to open the popup;
// sits beside the bar (top layer) and never takes keyboard focus.
PanelWindow {
  id: edge

  signal reached()
  property string statusText: ""
  property color statusColor: Commons.Color.accent

  readonly property bool hovered: area.containsMouse

  color: "transparent"
  implicitWidth: 1
  anchors {
    top: true
    bottom: true
    right: true
  }
  exclusiveZone: 0
  WlrLayershell.namespace: "omarchy-workspace-launcher-edge"
  WlrLayershell.layer: WlrLayer.Top
  WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

  MouseArea {
    id: area
    anchors.fill: parent
    hoverEnabled: true
    acceptedButtons: Qt.NoButton
  }

  Rectangle {
    visible: area.containsMouse && edge.statusText !== ""
    anchors.right: parent.right
    anchors.top: parent.top
    anchors.topMargin: Style.space(12)
    width: Style.space(54)
    height: Style.space(22)
    radius: Style.space(5)
    color: Commons.Color.popups.background
    border.width: 1
    border.color: edge.statusColor
    Text {
      anchors.centerIn: parent
      textFormat: Text.PlainText
      text: edge.statusText
      color: edge.statusColor
      font.family: Style.font.family
      font.pixelSize: Style.font.caption
      font.bold: true
    }
  }

  // One second against the edge: a pointer merely passing by does not open
  // the popup; one deliberately held there does.
  Timer {
    interval: 1000
    running: area.containsMouse
    onTriggered: edge.reached()
  }
}
