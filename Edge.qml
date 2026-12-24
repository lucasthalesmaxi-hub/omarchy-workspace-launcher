import QtQuick
import Quickshell
import Quickshell.Wayland

// The right edge of the screen, one pixel wide, which reports when the pointer
// is held against it. Used by the optional edge gesture to open the popup;
// sits beside the bar (top layer) and never takes keyboard focus.
PanelWindow {
  id: edge

  signal reached()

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

  // One second against the edge: a pointer merely passing by does not open
  // the popup; one deliberately held there does.
  Timer {
    interval: 1000
    running: area.containsMouse
    onTriggered: edge.reached()
  }
}
