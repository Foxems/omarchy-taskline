pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import QtQuick.Controls as Controls
import Quickshell.Hyprland
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "Format.js" as Format

FocusScope {
  id: table
  required property var strings
  required property var sourceFeed
  signal dismiss()
  focus: true
  property bool mine: false
  property bool appsOnly: false
  property string sortKey: "cpu"
  property bool descending: true
  property var picked: null
  property string pending: ""
  readonly property string query: search.text.trim().toLowerCase()
  readonly property int lineHeight: Style.space(29)
  readonly property int gap: Style.space(8)
  readonly property bool narrow: width < Style.space(540)
  readonly property var stateKeys: ({ R: "running", S: "sleeping", D: "waiting", T: "stopped",
                                     t: "traced", Z: "zombie", X: "dead", I: "idle" })
  readonly property var windows: {
    const titles = new Map()
    if (appsOnly) {
      for (const window of Hyprland.toplevels.values) {
        const pid = Number(window.lastIpcObject?.pid)
        if (!pid) continue
        const title = String(window.title || "").slice(0, 256).replace(/\s+/g, " ")
        if (!titles.has(pid)) titles.set(pid, [])
        titles.get(pid).push(title)
      }
    }
    return titles
  }
  readonly property var rows: {
    const key = sortKey
    const direction = descending ? -1 : 1
    const filter = query
    const list = (sourceFeed.frame?.rows || []).filter(r =>
      (!mine || r.mine) && (!appsOnly || windows.has(r.pid)) &&
      (!filter || r.name.toLowerCase().includes(filter) || String(r.pid).includes(filter)
        || r.user.toLowerCase().includes(filter)
        || (appsOnly && windows.get(r.pid).some(title => title.toLowerCase().includes(filter)))))
    return list.sort((a, b) => {
      const x = a[key], y = b[key]
      if (x == null && y != null) return 1
      if (y == null && x != null) return -1
      if (x !== y) return x < y ? -direction : direction
      if (key === "cpu" && a.rss !== b.rss) return b.rss - a.rss
      return a.pid - b.pid
    })
  }
  readonly property int pickedIndex: picked ? rows.findIndex(r => same(r, picked)) : -1
  readonly property var selected: rows[pickedIndex] || null

  function same(a, b) {
    return !!a && !!b && a.pid === b.pid && a.start === b.start && a.name === b.name
  }
  function focusSearch() { search.forceActiveFocus() }
  function sortBy(key) {
    descending = sortKey === key ? !descending : ["cpu", "rss", "io"].includes(key)
    sortKey = key
    list.positionViewAtBeginning()
  }
  function step(delta) {
    const i = Math.max(0, Math.min(rows.length - 1, pickedIndex + delta))
    if (rows[i]) {
      picked = rows[i]
      list.positionViewAtIndex(i, ListView.Contain)
    }
  }
  function ask(action) {
    if (!selected?.allowed) return
    pending = action
    cancel.forceActiveFocus()
  }
  function finish(confirmed) {
    if (confirmed && same(selected, picked)) sourceFeed.act(picked, pending)
    pending = ""
    search.forceActiveFocus()
  }
  function back() {
    if (pending) finish(false)
    else if (query) search.clear()
    else dismiss()
  }
  onQueryChanged: {
    picked = null
    list.positionViewAtBeginning()
  }
  onRowsChanged: if (picked && !rows.some(r => same(r, picked))) {
    picked = null
    if (pending) finish(false)
  }
  Keys.onEscapePressed: back()
  Keys.onPressed: event => {
    if (pending) return
    if (event.key === Qt.Key_Down) step(1)
    else if (event.key === Qt.Key_Up) step(-1)
    else if (event.key === Qt.Key_F && event.modifiers === Qt.ControlModifier) {
      search.forceActiveFocus()
      search.selectAll()
    } else return
    event.accepted = true
  }

  component Cell: Label {
    id: cell
    required property string field
    required property string title
    property string value: ""
    property bool numeric: false
    property real fraction: 0
    readonly property bool header: parent.header
    readonly property bool sorted: table.sortKey === field
    text: header ? title + (sorted ? (table.descending ? " ↓" : " ↑") : "") : value
    font.bold: header
    color: header && sorted ? Commons.Color.accent : Commons.Color.popups.text
    opacity: header && !sorted ? 0.76 : 1
    height: table.lineHeight
    leftPadding: table.gap
    rightPadding: table.gap
    horizontalAlignment: numeric ? Text.AlignRight : Text.AlignLeft
    activeFocusOnTab: header
    Keys.onReturnPressed: if (header) table.sortBy(field)
    Keys.onSpacePressed: if (header) table.sortBy(field)
    Rectangle {
      z: -1
      anchors.right: parent.right
      anchors.verticalCenter: parent.verticalCenter
      height: parent.height - 2
      width: cell.header ? parent.width : Math.round(parent.width * Math.min(1, cell.fraction))
      color: Util.alpha(Commons.Color.accent, 0.16)
      visible: cell.header ? hit.containsMouse || cell.activeFocus : width > 0
    }
    MouseArea {
      id: hit
      anchors.fill: parent
      enabled: cell.header
      hoverEnabled: enabled
      cursorShape: Qt.PointingHandCursor
      onClicked: table.sortBy(cell.field)
    }
  }
  component Columns: Row {
    id: columns
    property bool header: false
    property var task: null
    height: table.lineHeight
    width: parent.width - table.gap
    Cell {
      width: Math.max(0, columns.width - cpu.width - rss.width - pid.width - owner.width - status.width - io.width)
      field: "name"
      title: table.strings.t("name")
      value: {
        const name = columns.task?.name || "—"
        const titles = table.windows.get(columns.task?.pid)
        return titles?.length ? name + "  ·  " + titles.join(" · ") : name
      }
    }
    Cell {
      id: pid
      width: !table.narrow || columns.width > Style.space(390) ? Style.space(83) : 0
      visible: width > 0
      numeric: true
      field: "pid"
      title: "PID"
      value: String(columns.task?.pid ?? "")
    }
    Cell {
      id: owner
      width: columns.width >= Style.space(650) ? Style.space(96) : 0
      visible: width > 0
      field: "user"
      title: table.strings.t("user")
      value: columns.task?.user || ""
    }
    Cell {
      id: status
      width: table.narrow ? 0 : Style.space(112)
      visible: width > 0
      field: "state"
      title: table.strings.t("state")
      value: columns.task ? table.strings.t(table.stateKeys[columns.task.state] || "unknown", columns.task.state) : ""
    }
    Cell {
      id: cpu
      width: Style.space(95)
      numeric: true
      field: "cpu"
      title: "CPU"
      value: Format.percent(I18n.formatNumber, columns.task?.cpu)
      fraction: (columns.task?.cpu || 0) / 100
    }
    Cell {
      id: rss
      width: Style.space(112)
      numeric: true
      field: "rss"
      title: table.strings.t("memory")
      value: Format.size(I18n.formatNumber, columns.task?.rss)
      fraction: columns.task ? columns.task.rss / table.sourceFeed.frame.ram : 0
    }
    Cell {
      id: io
      width: columns.width >= Style.space(765) ? Style.space(116) : 0
      visible: width > 0
      numeric: true
      field: "io"
      title: table.strings.t("diskIO")
      value: Format.rate(I18n.formatNumber, columns.task?.io)
    }
  }

  ColumnLayout {
    anchors.fill: parent
    spacing: table.gap
    enabled: !table.pending
    RowLayout {
      Layout.fillWidth: true
      spacing: table.gap
      TextField {
        id: search
        Layout.fillWidth: true
        Layout.minimumWidth: 1
        placeholderText: table.strings.t(table.appsOnly ? "searchApps" : "search")
        maximumLength: 128
        focus: true
        Keys.onDownPressed: table.step(1)
        Keys.onUpPressed: table.step(-1)
        Keys.onEscapePressed: table.back()
        onAccepted: if (!table.selected) table.step(1)
      }
      Control {
        text: table.strings.t("apps")
        tooltipText: table.strings.t("appsHint")
        selected: table.appsOnly
        bordered: true
        onClicked: {
          table.appsOnly = !table.appsOnly
          list.positionViewAtBeginning()
        }
      }
      Control {
        text: table.strings.t("mine")
        selected: table.mine
        bordered: true
        onClicked: {
          table.mine = !table.mine
          list.positionViewAtBeginning()
        }
      }
    }
    Rectangle {
      Layout.fillWidth: true
      implicitHeight: table.lineHeight
      color: Util.alpha(Commons.Color.popups.text, 0.06)
      Columns { header: true }
    }
    ListView {
      id: list
      Layout.fillWidth: true
      Layout.fillHeight: true
      Layout.minimumHeight: 0
      clip: true
      boundsBehavior: Flickable.StopAtBounds
      model: table.rows.length
      currentIndex: -1
      reuseItems: true
      Controls.ScrollBar.vertical: Controls.ScrollBar { width: table.gap }
      delegate: Rectangle {
        id: line
        required property int index
        readonly property var task: table.rows[index]
        height: table.lineHeight
        width: list.width
        color: table.pickedIndex === index ? Util.alpha(Commons.Color.accent, 0.21)
             : mouse.containsMouse ? Util.alpha(Commons.Color.popups.text, 0.08) : "transparent"
        Columns { task: line.task }
        MouseArea {
          id: mouse
          anchors.fill: parent
          hoverEnabled: true
          cursorShape: Qt.PointingHandCursor
          property var pressedTask: null
          onPressed: pressedTask = line.task
          onClicked: if (table.same(pressedTask, line.task)) {
            table.picked = line.task
            search.forceActiveFocus()
          }
        }
      }
      Label {
        anchors.centerIn: parent
        visible: !list.count
        text: table.strings.t(table.sourceFeed.frame ? "empty" : "reading")
      }
    }
    PanelSeparator { Layout.fillWidth: true }
    RowLayout {
      Layout.fillWidth: true
      spacing: table.gap
      ColumnLayout {
        Layout.fillWidth: true
        Layout.minimumWidth: 1
        spacing: Style.space(3)
        Label {
          Layout.fillWidth: true
          font.bold: true
          text: table.sourceFeed.message ? table.strings.t(table.sourceFeed.message)
              : table.selected ? table.selected.name + "  ·  PID " + table.selected.pid
                + (table.appsOnly ? "  ·  " + (table.windows.get(table.selected.pid) || []).join(" · ") : "")
              : table.strings.tn("count", list.count).arg(I18n.formatNumber(list.count))
        }
        Label {
          Layout.fillWidth: true
          font.pixelSize: Style.font.bodySmall
          opacity: 0.74
          text: table.sourceFeed.frame?.limited ? table.strings.t("limited")
              : !table.selected ? table.strings.t("hint")
              : table.strings.t("detail").arg(table.selected.parent)
                .arg(I18n.formatNumber(table.selected.threads))
                .arg(Format.duration(I18n.formatNumber, table.selected.age))
        }
      }
      Control {
        visible: !!table.selected?.allowed
        text: table.strings.t("force")
        onClicked: table.ask("force")
      }
      Control {
        visible: !table.selected || table.selected.allowed
        enabled: !!table.selected?.allowed
        text: table.strings.t("end")
        bordered: true
        onClicked: table.ask("end")
      }
      Label {
        visible: !!table.selected && !table.selected.allowed
        text: table.strings.t("readOnly")
        opacity: 0.72
      }
    }
  }

  Rectangle {
    anchors.fill: parent
    visible: !!table.pending
    color: Commons.Color.popups.background
    MouseArea { anchors.fill: parent; acceptedButtons: Qt.AllButtons }
    ColumnLayout {
      anchors.centerIn: parent
      width: Math.min(parent.width, Style.space(480))
      spacing: Style.space(14)
      Label {
        Layout.fillWidth: true
        font.pixelSize: Style.font.heading
        font.bold: true
        text: table.pending ? table.strings.t(table.pending + "Question") : ""
      }
      Label {
        Layout.fillWidth: true
        text: table.selected ? "PID " + table.selected.pid + "  ·  " + table.selected.name : ""
      }
      Label {
        Layout.fillWidth: true
        wrapMode: Text.WordWrap
        maximumLineCount: 5
        text: table.pending ? table.strings.t(table.pending + "Warning") : ""
      }
      RowLayout {
        Layout.alignment: Qt.AlignRight
        Control {
          id: cancel
          text: table.strings.t("cancel")
          onClicked: table.finish(false)
        }
        Control {
          enabled: !!table.selected?.allowed && !table.sourceFeed.waiting
          text: table.pending ? table.strings.t(table.pending) : ""
          foreground: Commons.Color.urgent
          bordered: true
          onClicked: table.finish(true)
        }
      }
    }
  }
}
