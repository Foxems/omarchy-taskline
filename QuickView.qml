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
  readonly property var dataNow: feed.frame
  readonly property int gap: Style.space(12)
  signal expand()
  signal dismiss()
  implicitHeight: body.implicitHeight
  focus: true
  Keys.onEscapePressed: dismiss()
  Keys.onReturnPressed: expand()
  Keys.onEnterPressed: expand()

  Feed { id: feed; full: false }
  function tint(key) { return Format.metric(key,Commons.Color.popups.background,Commons.Color.accent) }

  function capacity(used, total) {
    if (!total) return "—"
    const unit = 1024 ** 3
    return I18n.formatNumber(used / unit, 2) + " / " + I18n.formatNumber(total / unit, 1) + " GiB"
  }
  component Meter: ColumnLayout {
    id: meter
    required property string metric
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
        color: page.tint(meter.metric)
      }
    }
  }
  component Traffic: RowLayout {
    id: traffic
    required property string metric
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
        Layout.preferredWidth: Style.space(106)
        Layout.fillWidth: false
        spacing: Style.space(4)
        Label {
          color: page.tint(traffic.metric)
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
        text: page.strings.t("uptime").arg(Format.duration(I18n.formatNumber, page.dataNow?.uptime))
        opacity: 0.75
      }
    }
    PanelSeparator { Layout.fillWidth: true }
    ColumnLayout {
      visible: !feed.failed
      Layout.fillWidth: true
      spacing: page.gap
      Meter {
        metric: "cpu"
        label: "CPU"
        value: Format.temperature(I18n.formatNumber, page.dataNow?.temperature, "   ")
               + Format.percent(I18n.formatNumber, page.dataNow?.cpu)
        fraction: (page.dataNow?.cpu || 0) / 100
      }
      Meter {
        metric: "gpu"
        readonly property var gpu: page.dataNow?.gpus?.[0]
        visible: !!gpu
        label: gpu?.name || "GPU"
        value: gpu?.asleep ? page.strings.t("sleeping")
             : Format.temperature(I18n.formatNumber, gpu?.temperature, "   ") + Format.percent(I18n.formatNumber, gpu?.busy)
        fraction: (gpu?.busy || 0) / 100
      }
      Meter {
        metric: "memory"
        label: page.strings.t("memory")
        value: page.capacity(page.dataNow?.used, page.dataNow?.ram)
        fraction: page.dataNow ? page.dataNow.used / page.dataNow.ram : 0
      }
      RowLayout {
        visible: !!page.dataNow?.swap
        Label { text: page.strings.t("swap"); Layout.fillWidth: true }
        Label { text: page.capacity(page.dataNow?.swapped, page.dataNow?.swap) }
      }
      Traffic {
        metric: "network"
        label: page.strings.t("network")
        first: "↓"
        second: "↑"
        rates: page.dataNow?.net
      }
      Traffic {
        metric: "disk"
        label: page.strings.t("disk")
        first: "R"
        second: "W"
        rates: page.dataNow?.disk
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
      visible: !feed.failed
      Layout.fillWidth: true
      Layout.topMargin: Style.space(4)
      text: page.strings.t("expand")
      bordered: true
      iconText: "󰨇"
      onClicked: page.expand()
    }
  }
}
