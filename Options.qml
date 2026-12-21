pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import Quickshell.Io
import qs.Commons
import qs.Commons as Commons

Pane {
  id: options
  required property var prefs
  required property var strings
  property string shortcutState: ""
  property string shortcutMessage: ""
  property var pendingFocus: null
  property bool resetArmed: false
  Timer { interval: 4000; running: options.resetArmed; onTriggered: options.resetArmed = false }
  readonly property bool changing: shortcut.running && shortcut.action !== "status"
  function changeColumn(field, direction, action, restore) {
    pendingFocus = restore ? { field: field, action: action } : null
    if (restore) Qt.callLater(restoreFocus)
    options.prefs.change(field, direction)
  }
  function restoreFocus() {
    const target = pendingFocus
    if (!target) return
    pendingFocus = null
    for (let i = 0; i < columnRepeater.count; i++) {
      const item = columnRepeater.itemAt(i)
      if (item && item.modelData === target.field) {
        item.focusControl(target.action)
        return
      }
    }
  }
  Process {
    id: shortcut
    property string action: "status"
    property bool failed: false
    command: {
      const args = ["python3","-I","-B","-S",
        decodeURIComponent(String(Qt.resolvedUrl("Shortcut.py")).replace(/^file:\/\//,"")), action]
      // Detach mutations so Quickshell SIGKILL on unload cannot interrupt rollback.
      return action === "status" ? args : ["/usr/bin/setsid","--fork","--wait"].concat(args)
    }
    Component.onCompleted: running = true
    stdout: StdioCollector {
      onStreamFinished: {
        if (shortcut.failed) return
        const result = text.trim()
        if (["on","off"].includes(result)) {
          options.shortcutState = result
          options.shortcutMessage = ""
        } else if (result === "shortcutShadowed") {
          options.shortcutState = "shadowed"
          options.shortcutMessage = "shortcutConflict"
        } else {
          options.shortcutMessage = result || "shortcutError"
          if (result !== "shortcutInvalid" && result !== "shortcutRollback")
            options.shortcutState = ""
        }
      }
    }
    onExited: code => {
      if (code !== 0) {
        shortcut.failed = true
        options.shortcutState = ""
        options.shortcutMessage = "shortcutError"
      }
    }
  }
  signal done()
  contentHeight: body.implicitHeight
  Keys.onEscapePressed: if (!changing) done()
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
        text: "Taskline 0.3.4"
        font.pixelSize: Style.font.bodySmall
        opacity: 0.65
      }
      Item { visible: options.width < Style.space(520); Layout.fillWidth: true }
      Control {
        objectName: "resetSettings"
        text: options.strings.t(options.resetArmed ? "resetAgain" : "reset")
        destructive: options.resetArmed
        onClicked: {
          if (options.resetArmed) options.prefs.reset()
          options.resetArmed = !options.resetArmed
        }
      }
      Control { text: options.strings.t("done"); enabled: !options.changing; bordered: true; onClicked: options.done() }
    }
    Section { title: options.strings.t("appearance") }
    RowLayout {
      Label { Layout.fillWidth: true; text: options.strings.t("icons") }
      Lever {
        checked: options.prefs.icons
        label: options.strings.t("icons")
        onToggled: options.prefs.icons = !options.prefs.icons
      }
    }
    RowLayout {
      Label { Layout.fillWidth: true; text: options.strings.t("refresh") }
      Segments {
        readonly property var steps: [1,2,5]
        labels: steps.map(s => I18n.formatNumber(s) + " s")
        current: steps.indexOf(options.prefs.interval)
        onPicked: index => options.prefs.interval = steps[index]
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
      Lever {
        objectName: "tasklineShortcut"
        checked: options.shortcutState === "on" || options.shortcutState === "shadowed"
        enabled: !!options.shortcutState && !shortcut.running
        label: options.strings.t("shortcutLabel")
        onToggled: {
          if (!enabled) return
          shortcut.failed = false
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
        id: columnRepeater
        model: options.prefs.columns.concat(options.prefs.fields.filter(k => !options.prefs.columns.includes(k)))
        RowLayout {
          id: setting
          required property string modelData
          required property int index
          readonly property bool chosen: index < options.prefs.columns.length
          function focusControl(action) {
            const idx = ["narrower","wider","earlier","later"].indexOf(action)
            const button = idx >= 0 ? actionRepeater.itemAt(idx) : null
            if (button && button.enabled) button.forceActiveFocus()
            else toggle.forceActiveFocus()
          }
          Layout.fillWidth: true
          Layout.preferredWidth: 1
          spacing: Style.space(3)
          Control {
            id: toggle
            Layout.fillWidth: true
            leftAlign: true
            iconText: setting.chosen ? "󰄲" : "󰄱"
            text: options.prefs.title(options.strings, setting.modelData)
            iconColor: setting.chosen ? Commons.Color.accent : Commons.Color.popups.text
            opacity: setting.chosen ? 1 : 0.68
            onClicked: options.changeColumn(setting.modelData, 0, "", activeFocus)
          }
          Label {
            visible: setting.chosen && setting.width > Style.space(355)
            font.pixelSize: Style.font.bodySmall
            opacity: 0.7
            text: I18n.formatNumber(options.prefs.widthFor(setting.modelData)) + " px"
          }
          Repeater {
            id: actionRepeater
            model: setting.chosen ? ["narrower","wider","earlier","later"] : []
            Control {
              required property int index
              required property string modelData
              iconText: ["󰍴","󰐕","󰁝","󰁅"][index]
              tooltipText: options.strings.t(modelData)
              enabled: index === 2 ? setting.index > 0 : index !== 3 || setting.index < options.prefs.columns.length - 1
              onClicked: {
                if (index < 2) options.prefs.resize(setting.modelData, index ? 12 : -12)
                else options.changeColumn(setting.modelData, index === 2 ? -1 : 1, modelData, activeFocus)
              }
            }
          }
        }
      }
    }
  }
}
