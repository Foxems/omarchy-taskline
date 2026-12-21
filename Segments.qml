import QtQuick
import QtQuick.Layouts
import qs.Commons
import qs.Commons as Commons

// One choice out of a few, in a single frame. The model is a count, so a
// refreshed list of the same labels keeps keyboard focus.
Rectangle {
  id: strip
  property var labels: []
  property int current: -1
  signal picked(int index)
  implicitHeight: Style.space(30)
  implicitWidth: cells.implicitWidth + 2
  color: "transparent"
  radius: Style.cornerRadius
  border.color: Qt.alpha(Commons.Color.popups.text,0.18)
  opacity: enabled ? 1 : 0.45
  RowLayout {
    id: cells
    anchors.fill: parent
    anchors.margins: 1
    spacing: 0
    Repeater {
      model: strip.labels.length
      Rectangle {
        id: cell
        required property int index
        readonly property bool selected: index === strip.current
        readonly property bool hot: hit.containsMouse || activeFocus
        Layout.fillWidth: true
        Layout.fillHeight: true
        implicitWidth: caption.implicitWidth + Style.space(18)
        radius: Math.max(0,Style.cornerRadius - 1)
        color: selected ? Qt.alpha(Commons.Color.accent,0.16) : hot ? Qt.alpha(Commons.Color.popups.text,0.07) : "transparent"
        border.width: activeFocus ? 1 : 0
        border.color: Commons.Color.accent
        activeFocusOnTab: true
        Accessible.role: Accessible.RadioButton
        Accessible.name: caption.text
        Accessible.checked: selected
        Accessible.onPressAction: strip.choose(index)
        Keys.onReturnPressed: strip.choose(index)
        Keys.onEnterPressed: strip.choose(index)
        Keys.onSpacePressed: strip.choose(index)
        Behavior on color { ColorAnimation { duration: Style.duration(100); easing.type: Easing.OutCubic } }
        Label {
          id: caption
          anchors.centerIn: parent
          width: Math.min(implicitWidth,cell.width - Style.space(4))
          text: strip.labels[cell.index] ?? ""
          color: cell.selected || cell.hot ? Commons.Color.accent : Commons.Color.popups.text
        }
        MouseArea {
          id: hit
          anchors.fill: parent
          hoverEnabled: true
          cursorShape: Qt.PointingHandCursor
          onClicked: strip.choose(cell.index)
        }
      }
    }
  }
  function choose(index) { if (index !== current) picked(index) }
}
