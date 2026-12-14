pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "Format.js" as Format

FocusScope {
  id: page
  required property var strings
  required property bool full
  readonly property var dataNow: feed.frame
  readonly property bool wide: full && width >= Style.space(665)
  readonly property int gap: Style.space(12)
  signal expand()
  signal dismiss()
  implicitHeight: full ? Style.space(604) : body.implicitHeight
  focus: true
  Keys.onEscapePressed: dismiss()
  Keys.onReturnPressed: if (!full) expand()
  Keys.onEnterPressed: if (!full) expand()

  Feed { id: feed; full: page.full }

  function capacity(used, total) {
    if (!total) return "—"
    const unit = 1024 ** 3
    return I18n.formatNumber(used / unit, 2) + " / " + I18n.formatNumber(total / unit, 1) + " GiB"
  }
  component Meter: ColumnLayout {
    id: meter
    required property string label
    required property string value
    required property real fraction
    Layout.fillWidth: true
    spacing: Style.space(5)
    RowLayout {
      Layout.fillWidth: true
      Label { text: meter.label; Layout.fillWidth: true }
      Label { text: meter.value; font.bold: true }
    }
    Rectangle {
      id: track
      Layout.fillWidth: true
      implicitHeight: Style.space(4)
      color: Util.alpha(Commons.Color.popups.text, 0.14)
      Rectangle {
        height: parent.height
        width: Math.round(track.width * Math.min(1, Math.max(0, meter.fraction)))
        color: Commons.Color.accent
      }
    }
  }
  component Traffic: RowLayout {
    id: traffic
    required property string label
    required property string first
    required property string second
    required property var rates
    Layout.fillWidth: true
    spacing: Style.space(12)
    Label { text: traffic.label; Layout.fillWidth: true }
    Repeater {
      model: 2
      RowLayout {
        required property int index
        Layout.preferredWidth: Style.space(page.wide ? 118 : 106)
        Layout.fillWidth: false
        spacing: Style.space(4)
        Label {
          color: Commons.Color.accent
          text: parent.index ? traffic.second : traffic.first
          font.bold: true
        }
        Label {
          Layout.fillWidth: true
          Layout.minimumWidth: 0
          horizontalAlignment: Text.AlignRight
          text: Format.rate(I18n.formatNumber, traffic.rates?.[parent.index])
        }
      }
    }
  }
  ColumnLayout {
    id: body
    anchors.fill: parent
    spacing: page.gap
    RowLayout {
      Layout.fillWidth: true
      spacing: Style.space(9)
      Label {
        text: "󰐰"
        font.pixelSize: Style.space(22)
        color: Commons.Color.accent
      }
      Label { text: "Taskline"; font.pixelSize: Style.font.heading; font.bold: true }
      Item { Layout.fillWidth: true }
      Label {
        visible: page.wide && !!page.dataNow?.swap
        text: page.strings.t("swap") + "  " + page.capacity(page.dataNow?.swapped, page.dataNow?.swap)
        opacity: 0.75
        Layout.rightMargin: page.gap
      }
      Label {
        text: page.strings.t("uptime").arg(Format.duration(I18n.formatNumber, page.dataNow?.uptime))
        opacity: 0.75
      }
      Control {
        visible: page.full
        iconText: "󰅖"
        tooltipText: page.strings.t("close")
        onClicked: page.dismiss()
      }
    }
    PanelSeparator { Layout.fillWidth: true }
    GridLayout {
      visible: !feed.failed && (!page.full || page.height >= Style.space(375))
      Layout.fillWidth: true
      columns: page.wide ? 2 : 1
      columnSpacing: page.gap * 3
      rowSpacing: page.gap
      ColumnLayout {
        Layout.fillWidth: true
        Layout.preferredWidth: 1
        spacing: page.gap
        Meter {
          label: "CPU"
          value: Format.percent(I18n.formatNumber, page.dataNow?.cpu)
          fraction: (page.dataNow?.cpu || 0) / 100
        }
        Meter {
          label: page.strings.t("memory")
          value: page.capacity(page.dataNow?.used, page.dataNow?.ram)
          fraction: page.dataNow ? page.dataNow.used / page.dataNow.ram : 0
        }
        RowLayout {
          visible: !page.wide && !!page.dataNow?.swap
          Label { text: page.strings.t("swap"); Layout.fillWidth: true }
          Label { text: page.capacity(page.dataNow?.swapped, page.dataNow?.swap) }
        }
      }
      ColumnLayout {
        Layout.fillWidth: true
        Layout.preferredWidth: 1
        spacing: page.wide ? Style.space(17) : page.gap
        Traffic {
          label: page.strings.t("network")
          first: "↓"
          second: "↑"
          rates: page.dataNow?.net
        }
        Traffic {
          label: page.strings.t("disk")
          first: "R"
          second: "W"
          rates: page.dataNow?.disk
        }
      }
    }
    Label {
      visible: feed.failed
      Layout.fillWidth: true
      Layout.fillHeight: true
      text: page.strings.t("failed")
      wrapMode: Text.WordWrap
      maximumLineCount: 4
    }
    Control {
      visible: !page.full && !feed.failed
      Layout.fillWidth: true
      Layout.topMargin: Style.space(4)
      text: page.strings.t("expand")
      bordered: true
      iconText: "󰨇"
      onClicked: page.expand()
    }
    Loader {
      active: page.full && !feed.failed
      visible: active
      focus: active
      Layout.fillWidth: true
      Layout.fillHeight: true
      Layout.minimumHeight: 0
      sourceComponent: Processes {
        sourceFeed: feed
        strings: page.strings
        onDismiss: page.dismiss()
      }
    }
  }
}
