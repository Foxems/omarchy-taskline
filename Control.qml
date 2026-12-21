import QtQuick
import qs.Commons
import qs.Commons as Commons
import qs.Ui

Rectangle {
  id: chip
  property string text: ""
  property string iconText: ""
  property string tooltipText: ""
  property bool selected: false
  property bool bordered: false
  property bool leftAlign: false
  property bool destructive: false
  property color iconColor: ink
  property int horizontalPadding: Style.space(9)
  property color foreground: Commons.Color.popups.text
  readonly property bool hot: mouse.containsMouse || activeFocus
  readonly property color ink: destructive ? Commons.Color.urgent : selected || hot ? Commons.Color.accent : foreground
  signal clicked()
  activeFocusOnTab: true
  implicitHeight: Style.space(30)
  implicitWidth: !text ? implicitHeight : caption.implicitWidth + iconSpace + 2 * horizontalPadding
  readonly property int iconSpace: iconText ? Style.space(22) : 0
  color: mouse.pressed ? Qt.alpha(Commons.Color.accent,0.28)
    : selected ? Qt.alpha(Commons.Color.accent,mouse.containsMouse ? 0.24 : 0.16) : hot ? Qt.alpha(foreground,0.09) : "transparent"
  radius: Style.cornerRadius
  border.width: activeFocus || (bordered && !selected) ? 1 : 0
  border.color: activeFocus ? Commons.Color.accent : Qt.alpha(foreground,0.22)
  Behavior on color { ColorAnimation { duration: Style.duration(100); easing.type: Easing.OutCubic } }
  opacity: enabled ? 1 : 0.45
  Accessible.role: Accessible.Button
  Accessible.name: text || tooltipText
  Accessible.onPressAction: if (enabled) clicked()
  // A held key must not run on into whatever the first press opened.
  Keys.onReturnPressed: event => { if (!event.isAutoRepeat) clicked() }
  Keys.onEnterPressed: event => { if (!event.isAutoRepeat) clicked() }
  Keys.onSpacePressed: event => { if (!event.isAutoRepeat) clicked() }
  Row {
    id: row
    x: chip.leftAlign ? chip.horizontalPadding : Math.round((parent.width-width)/2)
    anchors.verticalCenter: parent.verticalCenter
    spacing: Style.space(6)
    OpticalGlyph {
      visible: !!chip.iconText
      text: chip.iconText
      color: chip.iconColor
      width: Style.space(16)
      height: chip.height
      paintedSize: Style.space(chip.iconText === "󰅖" ? 11 : 14)
      fontSize: Style.font.iconLarge
    }
    Label {
      id: caption
      visible: !!chip.text
      width: Math.max(0, Math.min(implicitWidth,chip.width - 2 * chip.horizontalPadding - chip.iconSpace))
      text: chip.text
      color: chip.ink
      height: chip.height
    }
  }
  MouseArea {
    id: mouse
    anchors.fill: parent
    hoverEnabled: true
    cursorShape: Qt.PointingHandCursor
    onClicked: chip.clicked()
  }
  Loader {
    active: mouse.containsMouse && !!chip.tooltipText
    anchors.fill: parent
    sourceComponent: PanelToolTip { visible: true; text: chip.tooltipText; width: Math.min(implicitWidth,Style.space(310)) }
  }
}
