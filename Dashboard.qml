pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "Format.js" as Format

FocusScope {
  id: page
  property bool embedded: false
  signal dismiss()
  signal returnToBoard()
  readonly property var dataNow: feed.frame
  readonly property string section: feed.page
  readonly property bool compact: width < Style.space(790)
  readonly property int gap: Style.space(14)
  readonly property bool hasBattery: !!dataNow?.batteries?.length
  readonly property bool managing: section === "startup" || section === "services"
  readonly property bool confirming: !!list.item?.pending || !!management.item?.pending
  readonly property var navigation: [
    ["processes", "󰉹"], ["cpu", "󰻠"], ["memory", "󰍛"],
    ["gpu", "󰢮"], ["disk", "󰋊"], ["network", "󰈀"]
  ].concat(hasBattery ? [["battery","󰁹"]] : [], [["startup","󰐊"],["services","󰒓"]])
  onHasBatteryChanged: if (section === "battery" && !hasBattery) go("processes")
  readonly property var gpu: dataNow?.gpus?.[gpuIndex] || dataNow?.gpus?.[0]
  property int gpuIndex: 0
  implicitWidth: Style.space(1026)
  implicitHeight: Style.space(612)
  focus: true

  Translations { id: strings; directory: Qt.resolvedUrl("i18n") }
  Preferences { id: prefs }
  readonly property alias preferences: prefs
  property string previous: "processes"
  Feed { id: feed; full: true; preferences: prefs; columns: list.item?.fields || [] }

  function openSearch(text) {
    const term = text.trim().slice(0,128)
    const key = term.toLowerCase() === "ram" ? "memory" : term.toLowerCase()
    const tab = navigation.find(tab => tab[0] === key || strings.t(tab[0]).toLowerCase() === key)
    if (key === "settings" || key === "battery" || tab) {
      go(tab ? tab[0] : key)
    } else {
      go("processes")
      list.item?.filterBy(term)
    }
  }
  function go(key) {
    if (confirming || feed.failed) return
    if (key === "settings" && section !== key) previous = section
    feed.page = key
    if (key === "processes") list.item?.focusSearch()
    else if (managing) management.item?.forceActiveFocus()
    else if (key === "settings") options.item?.forceActiveFocus()
    else detail.item?.forceActiveFocus()
  }
  function back() {
    if (embedded) returnToBoard()
    else dismiss()
  }
  function value(key) {
    const d = dataNow
    if (key === "startup" || key === "services") return ""
    if (!d) return "—"
    if (key === "battery") return Format.percent(I18n.formatNumber,d.batteries?.[0]?.charge)
    if (key === "processes") return d.rows ? strings.tn("count", d.rows.length).arg(I18n.formatNumber(d.rows.length)) : ""
    if (key === "cpu") return Format.percent(I18n.formatNumber, d.cpu)
    if (key === "gpu") return gpu?.asleep ? strings.t("sleeping") : Format.percent(I18n.formatNumber, gpu?.busy)
    if (key === "memory") return Format.percent(I18n.formatNumber, 100 * d.used / d.ram)
    const pair = key === "disk" ? d.disk : d.net
    return Format.rate(I18n.formatNumber, pair?.[0] == null ? null : pair[0] + pair[1])
  }
  Keys.onEscapePressed: section === "settings" ? go(previous) : back()
  Keys.onPressed: event => {
    if (event.modifiers !== Qt.ControlModifier || event.key < Qt.Key_1 || event.key > Qt.Key_6) return
    go(navigation[event.key - Qt.Key_1][0])
    event.accepted = true
  }

  component Tab: Rectangle {
    id: tab
    required property string sectionKey
    required property string glyph
    readonly property bool selected: page.section === sectionKey
    readonly property bool chart: !page.compact && ["cpu","gpu","disk","network","memory"].includes(sectionKey)
    readonly property string title: strings.t(sectionKey)
    implicitHeight: Style.space(page.compact ? 32 : ["startup","services"].includes(sectionKey) ? 42 : 57)
    implicitWidth: Style.space(page.compact ? 102 : 192)
    radius: Style.cornerRadius
    activeFocusOnTab: true
    Accessible.role: Accessible.PageTab
    Accessible.name: title
    Accessible.onPressAction: page.go(sectionKey)
    color: selected ? Util.alpha(Commons.Color.accent, 0.14)
         : hit.containsMouse || activeFocus ? Util.alpha(Commons.Color.popups.text, 0.07) : "transparent"
    border.width: activeFocus ? 1 : 0
    border.color: Commons.Color.accent
    Keys.onReturnPressed: page.go(sectionKey)
    Keys.onSpacePressed: page.go(sectionKey)
    Rectangle {
      visible: tab.selected
      anchors.left: parent.left
      anchors.bottom: parent.bottom
      width: page.compact ? parent.width : Style.space(3)
      height: page.compact ? Style.space(2) : parent.height
      color: Commons.Color.accent
    }
    RowLayout {
      anchors.fill: parent
      anchors.leftMargin: Style.space(10)
      anchors.rightMargin: Style.space(9)
      spacing: Style.space(7)
      Label {
        text: tab.glyph
        visible: !page.compact
        font.pixelSize: Style.space(18)
        color: tab.selected ? Commons.Color.accent : Commons.Color.popups.text
      }
      ColumnLayout {
        Layout.fillWidth: true
        spacing: Style.space(4)
        Label {
          Layout.fillWidth: true
          text: tab.title
          font.bold: true
          horizontalAlignment: page.compact ? Text.AlignHCenter : Text.AlignLeft
        }
        Label {
          Layout.fillWidth: true
          visible: !page.compact && !!text
          text: page.value(tab.sectionKey)
          font.pixelSize: Style.font.bodySmall
          opacity: 0.8
        }
      }
      Loader {
        active: tab.chart
        visible: active
        Layout.preferredWidth: Style.space(52)
        Layout.preferredHeight: Style.space(32)
        sourceComponent: Trace {
          compact: true
          samples: feed.history
          field: tab.sectionKey === "gpu" ? page.gpu?.id || "" : tab.sectionKey
          ink: tab.selected ? Commons.Color.accent : Util.alpha(Commons.Color.popups.text, 0.72)
        }
      }
    }
    MouseArea {
      id: hit
      anchors.fill: parent
      hoverEnabled: true
      cursorShape: Qt.PointingHandCursor
      onClicked: page.go(tab.sectionKey)
    }
  }

  ColumnLayout {
    anchors.fill: parent
    spacing: page.gap
    RowLayout {
      Layout.fillWidth: true
      spacing: Style.space(9)
      Control {
        visible: page.embedded
        text: page.compact ? "" : "Switchboard"
        iconText: I18n.rightToLeft ? "󰁔" : "󰁍"
        tooltipText: "Switchboard"
        onClicked: page.returnToBoard()
      }
      Label { text: "󰐰"; color: Commons.Color.accent; font.pixelSize: Style.space(23) }
      Label { text: "Taskline"; font.bold: true; font.pixelSize: Style.font.heading }
      Item { Layout.fillWidth: true }
      Label {
        visible: !page.compact
        opacity: 0.7
        text: strings.t("uptime").arg(Format.duration(I18n.formatNumber, page.dataNow?.uptime))
        Layout.rightMargin: page.gap
      }
      Control {
        text: page.compact ? "" : strings.t("settings")
        tooltipText: strings.t("settings")
        iconText: "⚙"
        selected: page.section === "settings"
        onClicked: page.go(selected ? page.previous : "settings")
      }
      Control {
        visible: page.section !== "settings" && !page.managing
        text: strings.t(feed.paused ? "resume" : "pause")
        iconText: feed.paused ? "󰐊" : "󰏤"
        bordered: true
        selected: feed.paused
        enabled: !feed.failed
        onClicked: feed.paused = !feed.paused
      }
      Control {
        iconText: "󰅖"
        tooltipText: strings.t("close")
        onClicked: page.dismiss()
      }
    }
    PanelSeparator { Layout.fillWidth: true }
    Label {
      visible: feed.failed
      Layout.fillWidth: true
      Layout.fillHeight: true
      text: strings.t("failed")
      wrapMode: Text.WordWrap
      maximumLineCount: 4
    }
    GridLayout {
      visible: !feed.failed
      Layout.fillWidth: true
      Layout.fillHeight: true
      columns: page.compact ? 1 : 2
      columnSpacing: page.gap
      rowSpacing: page.gap
      Flickable {
        id: rail
        Layout.fillHeight: !page.compact
        Layout.fillWidth: page.compact
        Layout.preferredWidth: page.compact ? 1 : Style.space(192)
        Layout.preferredHeight: page.compact ? tabs.height : 1
        contentWidth: tabs.width
        contentHeight: tabs.height
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        enabled: !page.confirming
        Grid {
          id: tabs
          columns: page.compact ? (rail.width < Style.space(510) || page.hasBattery ? 3 : 4) : 1
          spacing: Style.space(4)
          Repeater {
            model: page.navigation
            Tab {
              required property var modelData
              sectionKey: modelData[0]
              glyph: modelData[1]
              width: Math.floor((rail.width - (tabs.columns - 1) * tabs.spacing) / tabs.columns)
            }
          }
        }
      }
      Item {
        Layout.fillWidth: true
        Layout.fillHeight: true
        Loader {
          id: list
          anchors.fill: parent
          active: !feed.failed
          visible: page.section === "processes"
          focus: visible
          sourceComponent: Processes {
            sourceFeed: feed
            onConfigure: page.go("settings")
            strings: page.catalog
            onDismiss: page.back()
          }
        }
        Loader {
          id: detail
          anchors.fill: parent
          active: !page.managing && page.section !== "processes" && page.section !== "settings" && !feed.failed
          focus: active
          sourceComponent: Performance {
            dashboard: page
            history: feed.history
          }
        }
        Loader {
          id: management
          anchors.fill: parent
          active: page.managing
          focus: active
          sourceComponent: page.section === "startup" ? startupPage : servicePage
          Component { id: startupPage; Manage { startup: true; strings: page.catalog } }
          Component { id: servicePage; Manage { startup: false; strings: page.catalog } }
        }
        Loader {
          id: options
          anchors.fill: parent
          active: page.section === "settings"
          focus: active
          sourceComponent: Options {
            prefs: page.preferences
            strings: page.catalog
            onDone: page.go(page.previous)
          }
        }
      }
    }
  }
  readonly property alias catalog: strings
}
