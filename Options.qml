pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import QtQuick.Controls as Controls
import qs.Commons
import qs.Ui

Flickable {
  id: options
  required property var prefs
  required property var strings
  signal done()
  clip: true
  contentWidth: width
  contentHeight: body.implicitHeight
  boundsBehavior: Flickable.StopAtBounds
  Controls.ScrollBar.vertical: Controls.ScrollBar {}
  Keys.onEscapePressed: done()
  ColumnLayout {
    id: body
    width: parent.width - Style.space(14)
    spacing: Style.space(9)
    RowLayout {
      Label { Layout.fillWidth: true; text: options.strings.t("settings"); font.bold: true; font.pixelSize: Style.font.heading }
      Control { text: options.strings.t("reset"); onClicked: options.prefs.reset() }
      Control { text: options.strings.t("done"); bordered: true; onClicked: options.done() }
    }
    RowLayout {
      Label { Layout.fillWidth: true; text: options.strings.t("icons") }
      Control {
        selected: options.prefs.icons
        text: options.strings.t(selected ? "on" : "off")
        bordered: true
        onClicked: options.prefs.icons = !options.prefs.icons
      }
    }
    RowLayout {
      Label { Layout.fillWidth: true; text: options.strings.t("refresh") }
      Repeater {
        model: [1,2,5]
        Control {
          required property int modelData
          text: modelData + " s"
          selected: options.prefs.interval === modelData
          onClicked: options.prefs.interval = modelData
        }
      }
    }
    PanelSeparator { Layout.fillWidth: true }
    Label { text: options.strings.t("columns"); font.bold: true }
    Label {
      Layout.fillWidth: true
      text: options.strings.t("columnHint")
      opacity: 0.76
      wrapMode: Text.WordWrap
      maximumLineCount: 5
    }
    Repeater {
      model: options.prefs.columns.concat(options.prefs.fields.filter(k => !options.prefs.columns.includes(k)))
      RowLayout {
        id: setting
        required property string modelData
        required property int index
        readonly property bool chosen: index < options.prefs.columns.length
        Layout.fillWidth: true
        Control {
          Layout.fillWidth: true
          leftAlign: true
          iconText: setting.chosen ? "✓" : "+"
          text: options.prefs.title(options.strings, setting.modelData)
          selected: setting.chosen
          onClicked: options.prefs.change(setting.modelData,0)
        }
        Repeater {
          model: setting.chosen ? ["narrower","wider","earlier","later"] : []
          Control {
            required property int index
            required property string modelData
            text: ["−","+","↑","↓"][index]
            tooltipText: options.strings.t(modelData)
            enabled: index === 2 ? setting.index > 0 : index !== 3 || setting.index < options.prefs.columns.length - 1
            onClicked: {
              if (index < 2) options.prefs.resize(setting.modelData, index ? 12 : -12)
              else options.prefs.change(setting.modelData, index === 2 ? -1 : 1)
            }
          }
        }
      }
    }
  }
}
