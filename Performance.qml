pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import QtQuick.Controls as Controls
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "Format.js" as Format

Flickable {
  id: view
  required property var dashboard
  required property var history
  readonly property string section: dashboard.section
  readonly property var strings: dashboard.catalog
  readonly property var frame: dashboard.dataNow
  readonly property var gpu: dashboard.gpu
  readonly property var logical: frame?.logical || []
  readonly property var cores: {
    const groups = new Map()
    if (section === "cpu") for (const thread of logical) {
      if (!groups.has(thread.siblings)) groups.set(thread.siblings, [])
      groups.get(thread.siblings).push(thread)
    }
    return Array.from(groups.values())
  }
  readonly property bool ready: frame?.page === section
  readonly property int gap: Style.space(14)
  readonly property int seconds: chart.ready ? Math.max(1, Math.round(chart.span)) : 0
  readonly property string modelName: section === "cpu" ? frame?.model || ""
    : section === "gpu" ? gpu?.name || "" : ""
  readonly property bool small: width < Style.space(600)
  property bool showVolumes: false
  contentWidth: width
  contentHeight: body.implicitHeight
  clip: true
  boundsBehavior: Flickable.StopAtBounds
  Controls.ScrollBar.vertical: Controls.ScrollBar { width: Style.space(7) }
  onSectionChanged: { contentY = 0; showVolumes = false }
  onShowVolumesChanged: contentY = 0
  Keys.onDownPressed: contentY = Math.min(Math.max(0, contentHeight - height), contentY + Style.space(48))
  Keys.onUpPressed: contentY = Math.max(0, contentY - Style.space(48))

  function num(value, precision = 0, unit = "") {
    return value == null ? "—" : I18n.formatNumber(value, precision) + unit
  }
  function size(value) { return Format.size(I18n.formatNumber, value) }
  function rate(value) { return Format.rate(I18n.formatNumber, value) }
  function pct(value) { return Format.percent(I18n.formatNumber, value) }
  function temp(value) { return Format.temperature(I18n.formatNumber, value) || "—" }
  function facts() {
    const d = frame
    if (!d) return []
    if (section === "cpu") return [
      ["physical", num(cores.length)], ["logical", num(logical.length)],
      ["temperature", temp(d.temperature)], ["uptimeLabel", Format.duration(I18n.formatNumber, d.uptime)]
    ]
    if (section === "memory") return [
      ["installed", size(d.ram)], ["used", size(d.used)], ["available", size(d.ram - d.used)],
      ["cache", size(d.cache)], ["free", size(d.free)], ["shared", size(d.shared)],
      ["buffers", size(d.buffers)], ["dirty", size(d.dirty)]
    ]
    if (section === "gpu" && gpu) return [
      ["temperature", temp(gpu.temperature)], ["hotspot", temp(gpu.hotspot)],
      ["clock", num(gpu.clock, 0, " MHz")], ["power", num(gpu.power, 1, " W")],
      ["fan", num(gpu.fan, 0, " RPM")], ["driver", gpu.driver]
    ].filter(entry => entry[1] && entry[1] !== "—")
    if (section === "disk") return [["read", rate(d.disk[0])], ["write", rate(d.disk[1])]]
    if (section === "network") return [["receive", rate(d.net[0])], ["send", rate(d.net[1])]]
    return []
  }

  component Heading: Label {
    Layout.fillWidth: true
    font.bold: true
    font.pixelSize: Style.font.subtitle
  }
  component Caption: Label {
    opacity: 0.72
    font.pixelSize: Style.font.bodySmall
  }
  component Facts: GridLayout {
    id: factsGrid
    required property var items
    property int perRow: 4
    Layout.fillWidth: true
    columns: Math.max(1, Math.min(items.length, view.small ? 2 : perRow))
    columnSpacing: view.gap
    rowSpacing: view.gap
    Repeater {
      model: factsGrid.items.length
      ColumnLayout {
        id: fact
        required property int index
        readonly property var entry: factsGrid.items[index]
        Layout.fillWidth: true
        Layout.preferredWidth: 1
        spacing: Style.space(4)
        Caption { Layout.fillWidth: true; text: fact.entry ? view.strings.t(fact.entry[0]) : "" }
        Label { Layout.fillWidth: true; text: fact.entry?.[1] || "—"; font.pixelSize: Style.font.title; font.bold: true }
      }
    }
  }
  component Capacity: ColumnLayout {
    id: meter
    required property string label
    required property string detail
    required property real percent
    Layout.fillWidth: true
    spacing: Style.space(6)
    RowLayout {
      Layout.fillWidth: true
      Label { text: meter.label; Layout.fillWidth: true; font.bold: true }
      Label { text: meter.detail }
    }
    Rectangle {
      Layout.fillWidth: true
      implicitHeight: Style.space(6)
      color: Util.alpha(Commons.Color.popups.text, 0.12)
      Rectangle {
        width: parent.width * Math.max(0, Math.min(1, meter.percent))
        height: parent.height
        color: view.dashboard.tint(view.section)
      }
    }
  }
  // Adapted from Omarchy's power panel InfoPair.
  component Pair: Row {
    property string label: ""
    property string value: ""
    Layout.fillWidth: true
    spacing: Style.space(8)
    Caption { text: parent.label }
    Item { width: Math.max(0, parent.width - parent.children[0].implicitWidth - parent.children[2].implicitWidth - parent.spacing * 2); height: 1 }
    Label { text: parent.value }
  }

  ColumnLayout {
    id: body
    width: Math.max(0, view.width - Style.space(12))
    spacing: view.gap
    RowLayout {
      Layout.fillWidth: true
      Label { text: view.strings.t(view.section); font.pixelSize: Style.space(23); font.bold: true }
      Item { Layout.fillWidth: true }
      Repeater {
        model: view.section === "gpu" && view.frame?.gpus?.length > 1 ? view.frame.gpus.length : 0
        Control {
          required property int index
          text: "GPU " + view.frame.gpus[index].id.replace(/^card/, "")
          selected: view.dashboard.gpuIndex === index
          onClicked: view.dashboard.gpuIndex = index
        }
      }
      Label {
        text: view.dashboard.value(view.section)
        color: view.dashboard.tint(view.section)
        font.bold: true
        font.pixelSize: Style.space(21)
      }
    }
    Label {
      visible: !!text
      Layout.fillWidth: true
      text: view.modelName
      font.pixelSize: Style.font.title
    }
    ColumnLayout {
      visible: view.section !== "battery" && (view.section !== "gpu" || view.gpu?.busy != null)
      Layout.fillWidth: true
      spacing: Style.space(6)
      Item {
        Layout.fillWidth: true
        implicitHeight: Math.min(Style.space(view.section === "cpu" || view.section === "disk" ? 128 : 172),
                                 Math.max(Style.space(80), view.height * 0.32))
        Trace {
          id: chart
          ink: view.dashboard.tint(view.section)
          anchors.fill: parent
          samples: view.history
          field: view.section === "gpu" ? view.gpu?.id || "" : view.section
        }
        Caption {
          anchors.centerIn: parent
          visible: !chart.ready
          text: view.strings.t(view.dashboard.paused ? "pausedHint" : "collecting")
        }
      }
      RowLayout {
        Layout.fillWidth: true
        Caption { text: chart.ready ? view.strings.t("history").arg(view.num(view.seconds)) : ""; Layout.fillWidth: true }
        Repeater {
          model: [30,60,300,900]
          Control {
            required property int modelData
            text: modelData === 30 ? "30 s" : modelData / 60 + " min"
            selected: view.dashboard.preferences.seconds === modelData
            horizontalPadding: Style.space(6)
            onClicked: view.dashboard.preferences.seconds = modelData
          }
        }
      }
      RowLayout {
        visible: chart.split
        Layout.fillWidth: true
        Caption { color: chart.ink; opacity: 1; text: "━ " + view.strings.t(view.section === "network" ? "receive" : "read") }
        Caption { text: "━ " + view.strings.t(view.section === "network" ? "send" : "write") }
        Item { Layout.fillWidth: true }
        Caption { text: chart.ready ? "0 – " + view.rate(chart.ceiling) : "" }
      }
      Caption {
        Layout.fillWidth: true
        wrapMode: Text.WordWrap
        maximumLineCount: 2
        text: {
          const p = chart.hovered
          if (p) {
            const label = view.strings.t("ago").arg(view.num(chart.endTime-p.time))
            if (!chart.split) return label + "   " + view.pct(p[chart.field])
            return view.strings.t("directionStats").arg(label)
              .arg(view.strings.t(view.section === "network" ? "receive" : "read")).arg(view.rate(p[chart.field+"In"]))
              .arg(view.strings.t(view.section === "network" ? "send" : "write")).arg(view.rate(p[chart.field+"Out"]))
          }
          if (!chart.ready) return ""
          const values = chart.points.map(p => p[chart.field])
          const fmt = v => chart.split ? view.rate(v) : view.pct(v)
          return view.strings.t(chart.split ? "combinedStats" : "stats").arg(fmt(Math.min(...values)))
              .arg(fmt(values.reduce((a,b)=>a+b,0)/values.length)).arg(fmt(Math.max(...values)))
        }
      }
    }
    Label {
      visible: view.section === "gpu" && view.gpu?.busy == null
      Layout.fillWidth: true
      wrapMode: Text.WordWrap
      maximumLineCount: 3
      text: view.strings.t(view.gpu?.asleep ? "sleeping" : "noGpuStats")
    }
    Facts {
      visible: view.ready && items.length > 0
      items: view.facts()
      perRow: view.section === "gpu" ? 3 : 4
    }
    PanelSeparator { Layout.fillWidth: true }
    Caption {
      visible: view.dashboard.paused && !view.ready && chart.ready
      Layout.fillWidth: true
      text: view.strings.t("pausedHint")
    }
    Loader {
      Layout.fillWidth: true
      active: view.ready
      sourceComponent: view.section === "cpu" ? processor : view.section === "disk" ? storage
        : view.section === "network" ? network : view.section === "gpu" ? graphics
        : view.section === "battery" ? batteries : memory
    }
  }

  Component {
    id: batteries
    ColumnLayout {
      Caption {
        visible: !view.frame?.batteries?.length
        text: view.strings.t("noBattery")
      }
      Repeater {
        model: view.frame?.batteries?.length || 0
        ColumnLayout {
          id: pack
          required property int index
          readonly property var reading: view.frame?.batteries?.[index]
          Layout.fillWidth: true
          spacing: view.gap
          function capacity(n) {
            return reading?.energy ? view.num(n / 1e6,1," Wh") : view.num(n / 1000,0," mAh")
          }
          Capacity {
            label: (pack.reading?.id || "") + "  ·  " + view.strings.t(pack.reading?.status || "Unknown","—")
            detail: view.pct(pack.reading?.charge)
            percent: (pack.reading?.charge || 0) / 100
          }
          Facts {
            perRow: 3
            items: [
              ["health",view.pct(pack.reading?.health)], ["cycles",view.num(pack.reading?.cycles)],
              ["power",view.num(pack.reading?.watts,1," W")],
              ["fullCapacity",pack.reading?.full ? pack.capacity(pack.reading.full) : "—"],
              ["design",pack.reading?.design ? pack.capacity(pack.reading.design) : "—"],
              ["remaining",Format.duration(I18n.formatNumber,pack.reading?.remaining)]
            ]
          }
          PanelSeparator { Layout.fillWidth: true }
        }
      }
    }
  }
  Component {
    id: processor
    ColumnLayout {
      spacing: view.gap
      Heading { text: view.strings.t("perCore") }
      GridLayout {
        Layout.fillWidth: true
        columns: view.small ? 2 : 4
        columnSpacing: view.gap
        rowSpacing: view.gap
        Repeater {
          model: view.cores.length
          ColumnLayout {
            id: core
            required property int index
            Layout.fillWidth: true
            Layout.preferredWidth: 1
            spacing: Style.space(5)
            Label { text: view.strings.t("core").arg(view.num(core.index)); font.bold: true }
            Repeater {
              model: view.cores[core.index]?.length || 0
              ColumnLayout {
                id: thread
                required property int index
                readonly property var cpu: view.cores[core.index]?.[index]
                Layout.fillWidth: true
                spacing: Style.space(3)
                RowLayout {
                  Layout.fillWidth: true
                  Caption { text: "T" + view.num(thread.cpu?.id) }
                  Caption {
                    Layout.fillWidth: true
                    text: thread.cpu?.mhz != null ? view.num(thread.cpu.mhz / 1000, 2, " GHz") : ""
                    horizontalAlignment: Text.AlignHCenter
                  }
                  Label { text: view.pct(thread.cpu?.cpu); font.pixelSize: Style.font.bodySmall }
                }
                Rectangle {
                  Layout.fillWidth: true
                  implicitHeight: Style.space(3)
                  color: Util.alpha(Commons.Color.popups.text, 0.11)
                  Rectangle {
                    height: parent.height
                    width: parent.width * (thread.cpu?.cpu || 0) / 100
                    color: view.dashboard.tint("cpu")
                  }
                }
              }
            }
          }
        }
      }
    }
  }
  Component {
    id: memory
    ColumnLayout {
      spacing: view.gap
      Capacity {
        label: view.strings.t("memory")
        detail: view.size(view.frame.used) + " / " + view.size(view.frame.ram)
        percent: view.frame.used / view.frame.ram
      }
      Capacity {
        visible: !!view.frame.swap
        label: view.strings.t("swap")
        detail: view.size(view.frame.swapped) + " / " + view.size(view.frame.swap)
        percent: view.frame.swap ? view.frame.swapped / view.frame.swap : 0
      }
      Caption { text: view.strings.t("availableNote"); Layout.fillWidth: true; wrapMode: Text.WordWrap; maximumLineCount: 3 }
    }
  }
  Component {
    id: graphics
    ColumnLayout {
      spacing: view.gap
      Capacity {
        visible: !!view.gpu?.vram && view.gpu?.used != null
        label: "VRAM"
        detail: view.size(view.gpu?.used) + " / " + view.size(view.gpu?.vram)
        percent: view.gpu?.vram ? (view.gpu.used || 0) / view.gpu.vram : 0
      }
      Pair { visible: !!view.gpu; label: view.strings.t("device"); value: view.gpu?.id || "" }
    }
  }
  Component {
    id: storage
    ColumnLayout {
      spacing: view.gap
      RowLayout {
        Layout.fillWidth: true
        Control {
          text: view.strings.t("drives")
          selected: !view.showVolumes
          onClicked: view.showVolumes = false
        }
        Control {
          text: view.strings.t("volumes")
          selected: view.showVolumes
          onClicked: view.showVolumes = true
        }
        Item { Layout.fillWidth: true }
      }
      Repeater {
        model: view.showVolumes ? 0 : view.frame?.drives?.length || 0
        ColumnLayout {
          id: disk
          required property int index
          readonly property var info: view.frame.drives?.[index]
          Layout.fillWidth: true
          spacing: Style.space(6)
          RowLayout {
            Layout.fillWidth: true
            Label { Layout.fillWidth: true; text: (disk.info?.id || "") + "   " + (disk.info?.name || ""); font.bold: true }
            Caption { text: Format.temperature(I18n.formatNumber, disk.info?.temperature, "   ") + view.size(disk.info?.size) }
          }
          Facts {
            perRow: 5
            items: [["read", view.rate(disk.info?.read)], ["write", view.rate(disk.info?.write)],
                    ["active", view.pct(disk.info?.busy)], ["iops", view.num(disk.info?.iops)],
                    ["latency", view.num(disk.info?.latency, 2, " ms")]]
          }
          PanelSeparator { Layout.fillWidth: true }
        }
      }
      Repeater {
        model: view.showVolumes ? view.frame?.volumes?.length || 0 : 0
        Capacity {
          required property int index
          readonly property var volume: view.frame.volumes?.[index]
          label: volume ? volume.path + "   " + volume.fs + "   " + volume.device : ""
          detail: view.strings.t("space").arg(view.size(volume?.available)).arg(view.size(volume?.total))
          percent: volume ? volume.used / volume.total : 0
        }
      }
      Caption {
        visible: view.showVolumes ? !view.frame?.volumes?.length : !view.frame?.drives?.length
        text: view.strings.t("noStorage")
      }
    }
  }
  Component {
    id: network
    ColumnLayout {
      spacing: view.gap
      Heading { text: view.strings.t("adapters") }
      Repeater {
        model: view.frame?.interfaces?.length || 0
        ColumnLayout {
          id: adapter
          required property int index
          readonly property var info: view.frame.interfaces?.[index]
          Layout.fillWidth: true
          spacing: Style.space(9)
          Heading { text: adapter.info ? adapter.info.id + "   " + view.strings.t(adapter.info.state, adapter.info.state) : "" }
          Facts {
            items: [["receive", view.rate(adapter.info?.rates[0])], ["send", view.rate(adapter.info?.rates[1])],
                    ["received", view.size(adapter.info?.received)], ["sentTotal", view.size(adapter.info?.sent)]]
          }
          PanelSeparator { Layout.fillWidth: true }
        }
      }
    }
  }
}
