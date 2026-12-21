import QtQuick
import QtQuick.Layouts
import qs.Commons
import qs.Ui

ToggleSwitch {
  property string label: ""
  Layout.rightMargin: -cursorPad
  trackHeight: Style.space(18)
  opacity: enabled ? 1 : 0.45
  activeFocusOnTab: true
  hasCursor: activeFocus
  Accessible.role: Accessible.CheckBox
  Accessible.name: label
  Accessible.checked: checked
  Accessible.onPressAction: toggled()
  Keys.onSpacePressed: event => { if (!event.isAutoRepeat) toggled() }
  Keys.onReturnPressed: event => { if (!event.isAutoRepeat) toggled() }
  Keys.onEnterPressed: event => { if (!event.isAutoRepeat) toggled() }
}
