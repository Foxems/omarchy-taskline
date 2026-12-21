import QtQuick
import QtQuick.Layouts
import qs.Commons
import qs.Commons as Commons
import qs.Ui

// A quiet caption with a rule. Anything declared inside sits after the rule.
RowLayout {
  id: section
  property string title: ""
  Layout.fillWidth: true
  Layout.minimumHeight: Style.space(28)
  spacing: Style.space(10)
  Label {
    text: section.title
    font.pixelSize: Style.font.bodySmall
    font.capitalization: Font.AllUppercase
    font.letterSpacing: Style.space(1)
    color: Qt.alpha(Commons.Color.popups.text,0.71)
  }
  PanelSeparator { Layout.fillWidth: true }
}
