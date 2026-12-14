pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import QtQuick.Controls as Controls
import Quickshell.Io
import qs.Commons
import qs.Commons as Commons
import qs.Ui

Flickable {
  id: options
  required property var prefs
  required property var strings
  property string shortcutState: ""
  property string shortcutMessage: ""
  readonly property bool changing: shortcut.running && shortcut.action !== "status"
  Process {
    id: shortcut
    property string action: "status"
    command: ["python3","-I","-B","-S",
      decodeURIComponent(String(Qt.resolvedUrl("Shortcut.py")).replace(/^file:\/\//,"")), action]
    Component.onCompleted: running = true
    stdout: StdioCollector {
      onStreamFinished: {
        const result = text.trim()
        if (["on","off"].includes(result)) {
          options.shortcutState = result
          options.shortcutMessage = ""
        } else {
          options.shortcutMessage = result || "shortcutError"
          if (result === "shortcutConflict") options.shortcutState = ""
        }
      }
    }
    onExited: code => { if (code !== 0) options.shortcutMessage = "shortcutError" }
  }
  signal done()
  clip: true
  contentWidth: width
  contentHeight: body.implicitHeight
  boundsBehavior: Flickable.StopAtBounds
  Controls.ScrollBar.vertical: Controls.ScrollBar {
    width: Style.space(6)
    policy: Controls.ScrollBar.AsNeeded
    active: true
  }
  Keys.onDownPressed: contentY = Math.min(Math.max(0,contentHeight-height), contentY + Style.space(36))
  Keys.onUpPressed: contentY = Math.max(0,contentY - Style.space(36))
  Keys.onEscapePressed: if (!changing) done()
  component Section: RowLayout {
    property alias title: heading.text
    Layout.fillWidth: true
    Layout.preferredHeight: Style.space(28)
    spacing: Style.space(10)
    Label {
      id: heading
      font.capitalization: Font.AllUppercase
      font.bold: true
      font.letterSpacing: 1
      font.pixelSize: Style.font.bodySmall
      color: Commons.Color.accent
    }
    PanelSeparator { Layout.fillWidth: true }
  }
  ColumnLayout {
    id: body
    width: parent.width - Style.space(14)
    spacing: Style.space(6)
    RowLayout {
      Label { text: options.strings.t("settings"); font.bold: true; font.pixelSize: Style.font.heading }
      Label {
        Layout.fillWidth: true
        Layout.minimumWidth: 0
        Layout.leftMargin: Style.space(6)
        visible: options.width >= Style.space(520)
        text: "Taskline 0.3.2"
        font.pixelSize: Style.font.bodySmall
        opacity: 0.65
      }
      Item { visible: options.width < Style.space(520); Layout.fillWidth: true }
      Control { text: options.strings.t("reset"); onClicked: options.prefs.reset() }
      Control { text: options.strings.t("done"); enabled: !options.changing; bordered: true; onClicked: options.done() }
    }
    Section { title: options.strings.t("appearance") }
    RowLayout {
      Label { Layout.fillWidth: true; text: options.strings.t("icons") }
      ToggleSwitch {
        checked: options.prefs.icons
        trackHeight: Style.space(18)
        Accessible.name: options.strings.t("icons")
        activeFocusOnTab: true
        hasCursor: activeFocus
        Keys.onSpacePressed: toggled()
        Keys.onReturnPressed: toggled()
        onToggled: options.prefs.icons = !options.prefs.icons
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
    Section { title: options.strings.t("shortcut") }
    RowLayout {
      Label {
        Layout.fillWidth: true
        text: options.strings.t("shortcutLabel")
        wrapMode: Text.WordWrap
        maximumLineCount: 2
      }
      ToggleSwitch {
        objectName: "tasklineShortcut"
        checked: options.shortcutState === "on"
        enabled: !!options.shortcutState && !shortcut.running
        opacity: enabled ? 1 : 0.5
        trackHeight: Style.space(18)
        Accessible.name: options.strings.t("shortcutLabel")
        activeFocusOnTab: true
        hasCursor: activeFocus
        Keys.onSpacePressed: toggled()
        Keys.onReturnPressed: toggled()
        onToggled: {
          if (!enabled) return
          shortcut.action = checked ? "disable" : "enable"
          shortcut.running = true
        }
      }
    }
    Label {
      Layout.fillWidth: true
      wrapMode: Text.WordWrap
      maximumLineCount: 3
      font.pixelSize: Style.font.bodySmall
      opacity: 0.8
      text: options.strings.t(options.changing ? "loading" : options.shortcutMessage || "shortcutHint")
    }
    Section { title: options.strings.t("columns") }
    Label {
      Layout.fillWidth: true
      text: options.strings.t("columnHint")
      opacity: 0.76
      wrapMode: Text.WordWrap
      maximumLineCount: 5
    }
    GridLayout {
      Layout.fillWidth: true
      columns: body.width >= Style.space(650) ? 2 : 1
      rows: Math.ceil(options.prefs.fields.length / columns)
      flow: GridLayout.TopToBottom
      columnSpacing: Style.space(24)
      rowSpacing: Style.space(5)
      Repeater {
        model: options.prefs.columns.concat(options.prefs.fields.filter(k => !options.prefs.columns.includes(k)))
        RowLayout {
          id: setting
          required property string modelData
          required property int index
          readonly property bool chosen: index < options.prefs.columns.length
          Layout.fillWidth: true
          Layout.preferredWidth: 1
          spacing: Style.space(3)
          Control {
            Layout.fillWidth: true
            leftAlign: true
            iconText: setting.chosen ? "󰄲" : "󰄱"
            text: options.prefs.title(options.strings, setting.modelData)
            iconColor: setting.chosen ? Commons.Color.accent : Commons.Color.popups.text
            opacity: setting.chosen ? 1 : 0.68
            onClicked: options.prefs.change(setting.modelData,0)
          }
          Label {
            visible: setting.chosen && setting.width > Style.space(355)
            font.pixelSize: Style.font.bodySmall
            opacity: 0.7
            text: I18n.formatNumber(options.prefs.widthFor(setting.modelData)) + " px"
          }
          Repeater {
            model: setting.chosen ? ["narrower","wider","earlier","later"] : []
            Control {
              required property int index
              required property string modelData
              iconText: ["󰍴","󰐕","󰁝","󰁅"][index]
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
}
