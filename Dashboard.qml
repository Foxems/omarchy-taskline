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
  readonly property bool paused: feed.paused
  readonly property string section: feed.page
  readonly property bool compact: width < Style.space(790) || height < Style.space(465)
  readonly property bool dense: height < Style.space(540)
  readonly property int gap: Style.space(dense ? 10 : 14)
  readonly property bool hasBattery: !!dataNow?.batteries?.length
  readonly property bool managing: section === "startup" || section === "services"
  readonly property bool confirming: !!list.item?.pending || !!management.item?.pending || !!management.item?.changing || !!options.item?.changing
  readonly property var navigation: [
    ["processes", "󰉹"], ["cpu", "󰻠"], ["memory", "󰍛"],
    ["gpu", "󰢮"], ["disk", "󰋊"], ["network", "󰈀"]
  ].concat(hasBattery ? [["battery","󰁹"]] : [], compact ? utilities.slice(0,hasBattery ? 3 : 2) : [])
  readonly property var utilities: [["startup","󰐊"],["services","󰒓"],["settings","󰢻"]]
  function tint(key) { return Format.metric(key, Commons.Color.popups.background, Commons.Color.accent) }
  onHasBatteryChanged: if (!hasBattery) {
    if (previous === "battery") previous = "processes"
    if (section === "battery") go("processes")
  }
  readonly property var gpu: dataNow?.gpus?.[gpuIndex] || dataNow?.gpus?.[0]
  property int gpuIndex: 0
  implicitWidth: Style.space(1026)
  implicitHeight: Style.space(612)
  focus: true

  Translations { id: strings; directory: Qt.resolvedUrl("i18n") }
  Preferences { id: prefs }
  readonly property alias preferences: prefs
  property string previous: "processes"
  property string startPage: "processes"
  Component.onCompleted: if (startPage !== "processes") go(startPage)
  Feed { id: feed; full: true; preferences: prefs; columns: list.item?.fields || [] }

  function openSearch(text) {
    if (confirming || feed.failed) return
    const term = text.trim().slice(0,128)
    const key = term.toLowerCase() === "ram" ? "memory" : term.toLowerCase()
    const tab = navigation.concat(utilities).find(tab => tab[0] === key || strings.t(tab[0]).toLowerCase() === key)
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
  // The kernel reports whole percentages, so a decimal would be invented.
  function charge(value) { return value == null ? "—" : I18n.formatNumber(value) + "%" }
  function value(key) {
    const d = dataNow
    if (utilities.some(item => item[0] === key)) return ""
    if (!d) return "—"
    if (key === "battery") return charge(d.batteries?.[0]?.charge)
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
    readonly property bool utility: page.utilities.some(item => item[0] === sectionKey)
    readonly property color tone: page.tint(sectionKey)
    readonly property bool iconOnly: page.compact && width < Style.space(78)
    objectName: "tab-" + sectionKey
    implicitHeight: page.compact ? Style.space(28) : utility ? Style.space(page.dense ? 31 : 35) : rail.tabHeight
    implicitWidth: Style.space(page.compact ? 102 : 192)
    radius: Style.cornerRadius
    activeFocusOnTab: true
    Accessible.role: Accessible.PageTab
    Accessible.name: title
    Accessible.onPressAction: page.go(sectionKey)
    color: selected ? Util.alpha(tone, 0.14)
         : hit.containsMouse || activeFocus ? Util.alpha(Commons.Color.popups.text, 0.07) : "transparent"
    border.width: activeFocus ? 1 : 0
    border.color: tone
    Keys.onReturnPressed: page.go(sectionKey)
    Keys.onSpacePressed: page.go(sectionKey)
    Rectangle {
      visible: tab.selected
      anchors.left: parent.left
      anchors.bottom: parent.bottom
      width: page.compact ? parent.width : Style.space(3)
      height: page.compact ? Style.space(2) : parent.height
      color: tab.tone
    }
    RowLayout {
      anchors.fill: parent
      anchors.leftMargin: Style.space(page.compact ? 2 : 10)
      anchors.rightMargin: Style.space(page.compact ? 2 : 9)
      spacing: Style.space(7)
      OpticalGlyph {
        text: tab.glyph
        visible: !page.compact || tab.iconOnly
        Layout.alignment: Qt.AlignCenter
        Layout.preferredWidth: Style.space(20)
        Layout.preferredHeight: Style.space(20)
        paintedSize: Style.space(15)
        color: tab.selected || tab.chart || tab.sectionKey === "battery" ? tab.tone : Commons.Color.popups.text
      }
      ColumnLayout {
        visible: !tab.iconOnly
        Layout.fillWidth: true
        spacing: Style.space(page.dense ? 1 : 4)
        Label {
          Layout.fillWidth: true
          text: tab.title
          font.pixelSize: page.compact && tab.width < Style.space(110) ? Style.font.bodySmall : Style.font.body
          color: tab.selected ? tab.tone : Commons.Color.popups.text
          horizontalAlignment: page.compact ? Text.AlignHCenter : Text.AlignLeft
        }
        Label {
          Layout.fillWidth: true
          visible: !page.compact && !!text
          text: page.value(tab.sectionKey)
          font.pixelSize: Style.font.bodySmall
          opacity: 0.7
        }
      }
      Loader {
        active: tab.chart
        visible: active
        Layout.preferredWidth: Style.space(60)
        Layout.preferredHeight: Style.space(26)
        sourceComponent: Trace {
          compact: true
          samples: feed.history
          field: tab.sectionKey === "gpu" ? page.gpu?.id || "" : tab.sectionKey
          ink: tab.tone
        }
      }
    }
    MouseArea {
      id: hit
      anchors.fill: parent
      hoverEnabled: true
      cursorShape: Qt.PointingHandCursor
      onClicked: page.go(tab.sectionKey)
      PanelToolTip { visible: tab.iconOnly && hit.containsMouse; text: tab.title }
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
        visible: page.compact && !page.hasBattery
        tooltipText: strings.t("settings")
        iconText: "󰢻"
        selected: page.section === "settings"
        onClicked: page.go(selected ? page.previous : "settings")
      }
      Control {
        visible: page.section !== "settings" && !page.managing
        text: page.width < Style.space(415) ? "" : strings.t(feed.paused ? "resume" : "pause")
        tooltipText: text ? "" : strings.t(feed.paused ? "resume" : "pause")
        iconText: feed.paused ? "󰐊" : "󰏤"
        selected: feed.paused
        enabled: !feed.failed && !!feed.frame
        onClicked: feed.paused = !feed.paused
      }
      Control {
        iconText: "󰅖"
        tooltipText: strings.t("close")
        onClicked: page.dismiss()
      }
    }
    PanelSeparator { Layout.fillWidth: true }
    Failure {
      visible: feed.failed
      Layout.fillWidth: true
      Layout.fillHeight: true
      strings: page.catalog
      onRetry: feed.retry()
    }
    GridLayout {
      visible: !feed.failed
      Layout.fillWidth: true
      Layout.fillHeight: true
      columns: page.compact ? 1 : 2
      columnSpacing: page.gap
      rowSpacing: page.gap
      Item {
        id: rail
        readonly property int tabHeight: Math.max(Style.space(36), Math.min(Style.space(55),
          Math.floor((height - footer.height - page.gap - tabs.spacing * (page.navigation.length - 1)) / page.navigation.length)))
        Layout.fillHeight: !page.compact
        Layout.fillWidth: page.compact
        Layout.preferredWidth: page.compact ? 1 : Style.space(192)
        Layout.preferredHeight: page.compact ? tabs.height : 1
        enabled: !page.confirming
        Flickable {
          anchors.fill: parent
          anchors.bottomMargin: page.compact ? 0 : footer.height + page.gap
          contentWidth: tabs.width
          contentHeight: tabs.height
          clip: true
          boundsBehavior: Flickable.StopAtBounds
          Grid {
            id: tabs
            columns: page.compact ? (page.hasBattery ? 5 : 4) : 1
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
        Column {
          id: footer
          objectName: "sidebarFooter"
          visible: !page.compact
          width: rail.width
          anchors.bottom: parent.bottom
          spacing: Style.space(4)
          PanelSeparator { width: parent.width }
          Repeater {
            model: page.compact ? [] : page.utilities
            Tab {
              required property var modelData
              sectionKey: modelData[0]
              glyph: modelData[1]
              width: rail.width
            }
          }
        }
      }
      Item {
        Layout.leftMargin: Style.space(6)
        Layout.rightMargin: Style.space(6)
        Rectangle {
          anchors.fill: parent
          anchors.margins: -Style.space(6)
          color: Qt.alpha(Commons.Color.popups.text,0.035)
          radius: Style.cornerRadius
        }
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
