import QtQuick
import qs.Commons
import qs.Commons as Commons
import qs.Ui

Button {
  foreground: Commons.Color.popups.text
  focusable: true
  horizontalPadding: Style.space(10)
  opacity: enabled ? 1 : 0.45
  Accessible.role: Accessible.Button
  Accessible.name: text || tooltipText
  Accessible.onPressAction: if (enabled) clicked()
}
