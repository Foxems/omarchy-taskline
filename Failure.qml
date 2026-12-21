import QtQuick
import QtQuick.Layouts
import qs.Commons

Item {
  id: failure
  required property var strings
  signal retry()
  onVisibleChanged: if (visible) again.forceActiveFocus()
  implicitHeight: body.implicitHeight + Style.space(24)
  ColumnLayout {
    id: body
    anchors.centerIn: parent
    width: Math.min(parent.width,Style.space(460))
    spacing: Style.space(14)
    Label {
      Layout.fillWidth: true
      horizontalAlignment: Text.AlignHCenter
      text: failure.strings.t("failed")
      wrapMode: Text.WordWrap
      maximumLineCount: 5
    }
    Control {
      id: again
      Layout.alignment: Qt.AlignHCenter
      text: failure.strings.t("retry")
      bordered: true
      onClicked: failure.retry()
    }
  }
}
