pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import QtQuick.Controls as Controls
import Quickshell
import Quickshell.Hyprland
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "Format.js" as Format
import "Applications.js" as Apps

FocusScope {
  id: table
  required property var strings
  required property var sourceFeed
  signal dismiss()
  focus: true
  signal configure()
  readonly property var prefs: sourceFeed.preferences
  readonly property bool mine: prefs.mine
  readonly property bool appsOnly: prefs.apps
  property var expanded: []
  property bool here: false
  // A window that opens without focus has no process ID until Hyprland is asked.
  onVisibleChanged: if (visible) Hyprland.refreshToplevels()
  Connections {
    target: Hyprland
    enabled: table.visible
    function onRawEvent(event) { if (event.name === "openwindow") Hyprland.refreshToplevels() }
  }
  readonly property string current: Hyprland.focusedMonitor?.activeWorkspace?.name || ""
  readonly property bool contextOpen: menu.visible || chooser.visible
  readonly property var desktopIcons: prefs.icons ? Apps.iconIndex(DesktopEntries.applications.values) : new Map()
  readonly property var windowIcons: {
    const icons = new Map()
    if (prefs.icons) for (const row of sourceFeed.frame?.rows || []) {
      const icon = windows.get(row.pid)?.[0]?.icon
      if (icon && row.mine) icons.set(row.name,icon)
    }
    return icons
  }
  readonly property var fields: prefs.columns
  property real pinnedNameWidth: -1
  property int fieldCount: -1
  readonly property real minNameWidth: Style.space(narrow ? 118 : 176)
  readonly property real dataWidth: fields.reduce((sum,k) => sum + prefs.widthFor(k), 0)
  readonly property real nameWidth: pinnedNameWidth >= 0
    ? Math.max(minNameWidth, Math.min(Math.max(minNameWidth, width - gap - 1), pinnedNameWidth))
    : Math.max(minNameWidth, width - gap - dataWidth)
  readonly property real viewport: Math.max(1, width - gap - nameWidth)
  property real scrollOffset: 0
  readonly property real maxOffset: Math.max(0, dataWidth - viewport)
  readonly property real offset: Math.round(Math.max(0, Math.min(maxOffset, scrollOffset)))
  property bool syncingScroll: false
  property int insertion: -1
  function setOffset(value) {
    const next = Math.max(0, Math.min(maxOffset, value))
    scrollOffset = next
    syncingScroll = true
    scroll.position = dataWidth > 0 ? next / dataWidth : 0
    syncingScroll = false
  }
  function scrollBy(delta) {
    setOffset(offset + delta)
  }
  onWidthChanged: pinnedNameWidth = -1
  onFieldsChanged: {
    if (fieldCount >= 0 && fields.length !== fieldCount) pinnedNameWidth = -1
    fieldCount = fields.length
  }
  Component.onCompleted: {
    fieldCount = fields.length
    if (visible) Hyprland.refreshToplevels()
  }
  onMaxOffsetChanged: setOffset(scrollOffset)
  onDataWidthChanged: setOffset(scrollOffset)
  Connections {
    target: table.prefs
    function onSizesChanged() { if (table.prefs.sizes === "{}") table.pinnedNameWidth = -1 }
  }
  function dropIndex(x) {
    let left = nameWidth - offset
    for (let i = 0; i < fields.length; i++) {
      const w = prefs.widthFor(fields[i])
      if (x < left + w / 2) return i
      left += w
    }
    return fields.length
  }
  readonly property string sortKey: fields.includes(prefs.sort) || prefs.sort === "name" ? prefs.sort : fields[0] || "name"
  readonly property bool descending: prefs.descending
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
    if (visible) {
      for (const window of Hyprland.toplevels.values) {
        const pid = Number(window.lastIpcObject?.pid)
        if (!pid) continue
        const title = String(window.title || "").slice(0, 256).replace(/\s+/g, " ")
        if (!titles.has(pid)) titles.set(pid, [])
        const id = window.wayland?.appId || window.lastIpcObject?.class || ""
        const entry = id ? DesktopEntries.heuristicLookup(id) : null
        titles.get(pid).push({title, id:entry?.id || id, name:entry?.name || id,
          icon:entry?.icon, workspace:window.workspace?.name || "", monitor:window.workspace?.monitor?.name || "",
          handle:window.wayland})
      }
    }
    return titles
  }
  function displayValue(row, field) {
    const raw = row?.group && ["command","pid","state","parent","nice"].includes(field) ? null : row?.[field]
    return raw == null || raw === "" ? null : raw
  }
  function compareRows(a, b, key, desc) {
    const direction = desc ? -1 : 1
    const x = displayValue(a, key), y = displayValue(b, key)
    if (x == null && y != null) return 1
    if (y == null && x != null) return -1
    if (key === "workspace" && x && y && x !== y) return direction * Apps.compareLists(x,y)
    if (x !== y) return x < y ? -direction : direction
    if (key === "cpu" && a.rss !== b.rss) return b.rss - a.rss
    return a.pid - b.pid
  }
  readonly property var rows: {
    const key = sortKey
    const desc = descending
    const filter = query
    const list = []
    for (const r of sourceFeed.frame?.rows || []) {
      if (mine && !r.mine) continue
      const wins = windows.get(r.pid)
      list.push(wins ? Object.assign({},r,{windows:wins, icon:wins[0].icon, workspace:Apps.workspaceNames(wins) || null}) : r)
    }
    const matches = r => !filter || r.name.toLowerCase().includes(filter) || String(r.pid).includes(filter)
        || r.user.toLowerCase().includes(filter) || !!r.windows?.some(w => w.title.toLowerCase().includes(filter))
    const compare = (a, b) => compareRows(a, b, key, desc)
    const result = appsOnly ? Apps.group(list, windows, expanded, matches, compare) : list.filter(matches).sort(compare)
    if (!here || !current) return result
    let include = false
    return result.filter(r => {
      if (!r.child) include = !!r.windows?.some(w => w.workspace === current)
      return include
    })
  }
  readonly property int pickedIndex: picked ? rows.findIndex(r => same(r, picked)) : -1
  readonly property var selected: rows[pickedIndex] || null

  function same(a, b) {
    return !!a && !!b && a.group === b.group && a.pid === b.pid && a.start === b.start && a.name === b.name
  }
  function filterBy(text) { search.text = text; focusSearch() }
  function focusSearch() { search.forceActiveFocus() }
  function toggle(row) {
    expanded = expanded.includes(row.group) ? expanded.filter(k => k !== row.group) : expanded.concat(row.group)
  }
  function activate(win) {
    if (win?.handle) {
      win.handle.activate()
      dismiss()
    }
  }
  function sortBy(key) {
    prefs.descending = sortKey === key ? !descending : !["name","user","command","state","workspace","pid","parent","nice"].includes(key)
    prefs.sort = key
    list.positionViewAtBeginning()
  }
  function step(delta) {
    const i = Math.max(0, Math.min(rows.length - 1, pickedIndex + delta))
    if (rows[i]) {
      picked = rows[i]
      list.positionViewAtIndex(i, ListView.Contain)
    }
  }
  // Walk the controls of an open menu without leaving it.
  function moveFocus(scope, forward) {
    let item = Window.activeFocusItem
    for (let i = 0; item && i < 200; i++) {
      item = item.nextItemInFocusChain(forward)
      for (let parent = item; parent; parent = parent.parent) {
        if (parent !== scope) continue
        if (item !== scope) {
          item.forceActiveFocus(forward ? Qt.TabFocusReason : Qt.BacktabFocusReason)
          return
        }
        break
      }
    }
  }
  function openMenu(point) {
    menu.point = point
    menu.visible = true
    menu.forceActiveFocus()
  }
  // Keys that edit text act on the table only when the search field has no use for them.
  function handleKey(event) {
    if (pending || contextOpen) return
    const key = Util.readingKey(event)
    const page = Math.max(1, Math.floor(list.height / list.rowHeight) - 1)
    const group = selected?.group
    if (key === Qt.Key_Down) step(1)
    else if (key === Qt.Key_Up) step(-1)
    else if (key === Qt.Key_PageDown) step(page)
    else if (key === Qt.Key_PageUp) step(-page)
    else if (key === Qt.Key_Home && !search.text) step(-rows.length)
    else if (key === Qt.Key_End && !search.text) step(rows.length)
    else if (key === Qt.Key_Right && !search.text && group && !expanded.includes(group)) toggle(selected)
    else if (key === Qt.Key_Left && !search.text && expanded.includes(group)) toggle(selected)
    else if (key === Qt.Key_Delete && !event.modifiers && !search.selectedText
             && search.cursorPosition === search.length && selected?.allowed) ask("end")
    else if (selected && (key === Qt.Key_Menu || key === Qt.Key_F10 && event.modifiers === Qt.ShiftModifier)) {
      list.positionViewAtIndex(pickedIndex, ListView.Contain)
      openMenu(list.itemAtIndex(pickedIndex).mapToItem(table, nameWidth / 2, list.rowHeight))
    } else if (key === Qt.Key_F && event.modifiers === Qt.ControlModifier) {
      search.forceActiveFocus()
      search.selectAll()
    } else return
    event.accepted = true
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
    if (chooser.visible) chooser.visible = false
    else if (menu.visible) menu.visible = false
    else if (pending) finish(false)
    else if (query) search.clear()
    else dismiss()
  }
  onQueryChanged: {
    picked = null
    list.positionViewAtBeginning()
  }
  onRowsChanged: if (picked && !rows.some(r => same(r, picked))) {
    menu.visible = false
    picked = null
    if (pending) finish(false)
  }
  Keys.onEscapePressed: back()
  Keys.onPressed: event => handleKey(event)

  component Cell: Label {
    id: cell
    required property string field
    required property string title
    property string value: ""
    property bool numeric: false
    property real fraction: 0
    required property bool header
    readonly property bool sorted: table.sortKey === field
    text: header ? title + (sorted ? (table.descending ? " ↓" : " ↑") : "") : value
    color: header && sorted ? Commons.Color.accent : Commons.Color.popups.text
    // Idle readings recede so the busy ones stand out.
    property bool idle: false
    opacity: header ? sorted ? 1 : 0.76 : idle ? 0.45 : 1
    height: table.lineHeight
    leftPadding: table.gap
    rightPadding: table.gap
    horizontalAlignment: numeric ? Text.AlignRight : Text.AlignLeft
    activeFocusOnTab: header
    Keys.onReturnPressed: if (header) table.sortBy(field)
    Keys.onEnterPressed: if (header) table.sortBy(field)
    Keys.onSpacePressed: if (header) table.sortBy(field)
    Rectangle {
      z: -1
      anchors.right: parent.right
      anchors.verticalCenter: parent.verticalCenter
      height: parent.height - 2
      width: cell.header ? parent.width : Math.round(parent.width * Math.min(1, cell.fraction))
      color: Qt.alpha(Format.metric(cell.field === "rss" ? "memory" : cell.field, Commons.Color.popups.background, Commons.Color.accent),0.16)
      visible: cell.header ? hit.containsMouse || cell.activeFocus : width >= Style.space(5)
    }
    MouseArea {
      id: hit
      anchors.fill: parent
      enabled: cell.header
      hoverEnabled: enabled
      cursorShape: Qt.PointingHandCursor
      acceptedButtons: Qt.LeftButton | Qt.RightButton
      property real startX
      property bool moving: false
      preventStealing: true
      onPressed: event => {
        startX = mapToItem(table,event.x,0).x
        moving = false
      }
      onPositionChanged: event => {
        if (!(pressedButtons & Qt.LeftButton) || cell.field === "name") return
        const x = mapToItem(table,event.x,0).x
        if (!moving && Math.abs(x - startX) < Style.space(5)) return
        moving = true
        if (x < table.nameWidth || x > table.width - table.gap)
          table.scrollBy(x < table.nameWidth ? -table.gap : table.gap)
        table.insertion = table.dropIndex(x)
      }
      onCanceled: table.insertion = -1
      onReleased: event => {
        if (moving) {
          const from = table.fields.indexOf(cell.field)
          const to = table.insertion - (table.insertion > from ? 1 : 0)
          table.insertion = -1
          if (to !== from) table.prefs.change(cell.field, to - from)
        } else if (event.button === Qt.RightButton) {
          chooser.point = mapToItem(table,event.x,event.y)
          chooser.visible = true
          chooser.forceActiveFocus()
        } else if (containsMouse) table.sortBy(cell.field)
      }
    }
    MouseArea {
      visible: cell.header && cell.field !== "name"
      anchors.right: parent.right
      height: parent.height
      width: table.gap
      cursorShape: Qt.SizeHorCursor
      preventStealing: true
      property real origin
      onPressed: event => {
        origin = mapToItem(table,event.x,0).x - cell.width
      }
      onPositionChanged: event => {
        if (!pressed) return
        const delta = mapToItem(table,event.x,0).x - origin - cell.width
        if (!delta) return
        if (table.pinnedNameWidth < 0) table.pinnedNameWidth = table.nameWidth
        table.prefs.resize(cell.field, delta)
      }
      Rectangle {
        anchors.right: parent.right
        width: 1; height: parent.height
        color: Qt.alpha(Commons.Color.popups.text,0.25)
      }
    }
  }
  component Columns: Item {
    id: columns
    property bool header: false
    property var task: null
    height: table.lineHeight
    width: parent.width - table.gap
    Cell {
      id: identity
      width: table.nameWidth
      header: columns.header
      field: "name"
      title: table.strings.t(table.appsOnly ? "apps" : "name")
      readonly property var row: columns.task
      leftPadding: table.gap + (row?.child ? Style.space(22) : 0) + (!header && table.prefs.icons ? Style.space(24) : 0)
      value: row?.group ? (table.expanded.includes(row.group) ? "▾ " : "▸ ") + row.name + "  " + I18n.formatNumber(row.members.length) : row?.name || "—"
      height: columns.height
      OpticalGlyph {
        visible: !identity.header && table.prefs.icons && !picture.visible
        x: picture.x
        anchors.verticalCenter: parent.verticalCenter
        width: picture.width
        height: width
        paintedSize: Style.space(13)
        text: identity.row?.child ? "󰁔" : "󰆍"
        color: Qt.alpha(Commons.Color.popups.text,0.43)
      }
      Image {
        id: picture
        readonly property string appIcon: identity.row?.icon || ""
        readonly property string taskName: identity.row?.name || ""
        visible: status === Image.Ready
        x: table.gap + (identity.row?.child ? Style.space(22) : 0)
        anchors.verticalCenter: parent.verticalCenter
        width: Style.space(18); height: width
        sourceSize: Qt.size(width,height)
        source: {
          if (!taskName || !table.prefs.icons) return ""
          const icon = appIcon || table.windowIcons.get(taskName) || Apps.iconFor(table.desktopIcons,taskName)
            || DesktopEntries.heuristicLookup(taskName)?.icon
          if (icon && /^\/usr\/share\/(icons|pixmaps)\/(?!.*\.\.)[\w+./-]+\.(png|svg|xpm)$/i.test(icon)) return "file://" + icon
          return icon && /^[a-z0-9_.+-]+$/i.test(icon) ? Quickshell.iconPath(icon,true) : ""
        }
      }
    }
    Item {
      x: table.nameWidth
      width: table.viewport
      height: parent.height
      clip: true
      Row {
        x: -table.offset
        Repeater {
          model: table.fields
          Cell {
            header: columns.header
            height: columns.height
            idle: raw == null || raw === 0 && !["pid","parent","nice"].includes(field)
            required property string modelData
            field: modelData
            width: table.prefs.widthFor(field)
            title: table.prefs.title(table.strings,field)
            numeric: !["user","state","command"].includes(field)
            readonly property var raw: table.displayValue(columns.task, field)
            value: {
              if (raw == null) return "—"
              if (field === "state") return table.strings.t(table.stateKeys[raw] || "unknown",raw)
              if (["cpu","gpu"].includes(field)) return Format.percent(I18n.formatNumber,raw)
              if (["rss","vram"].includes(field)) return Format.size(I18n.formatNumber,raw)
              if (["io","rx","tx"].includes(field)) return Format.rate(I18n.formatNumber,raw)
              if (field === "age") return Format.duration(I18n.formatNumber,raw)
              return String(raw)
            }
            fraction: field === "rss" ? (raw || 0) / (table.sourceFeed.frame?.ram || 1)
              : ["gpu","cpu"].includes(field) ? (raw || 0) / 100 : 0
          }
        }
      }
      Rectangle {
        visible: columns.header && table.insertion >= 0
        x: table.fields.slice(0,table.insertion).reduce((sum,k) => sum + table.prefs.widthFor(k),0) - table.offset - 1
        height: parent.height
        width: 2
        color: Commons.Color.accent
      }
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
        Keys.onPressed: event => table.handleKey(event)
        Keys.onEscapePressed: table.back()
        onAccepted: {
          if (!table.selected) table.step(1)
          else if (table.selected.group) table.toggle(table.selected)
          else table.activate(table.selected.windows?.[0])
        }
      }
      Control {
        text: table.strings.t("apps")
        tooltipText: table.strings.t("appsHint")
        selected: table.appsOnly
        onClicked: {
          table.prefs.apps = !table.appsOnly
          list.positionViewAtBeginning()
        }
      }
      Control {
        text: table.narrow ? "" : table.strings.t("here")
        iconText: table.narrow ? "󰖲" : ""
        tooltipText: table.strings.t("here")
        visible: !!table.current
        selected: table.here
        onClicked: table.here = !table.here
      }
      Control {
        text: table.strings.t("mine")
        selected: table.mine
        onClicked: {
          table.prefs.mine = !table.mine
          list.positionViewAtBeginning()
        }
      }
    }
    Rectangle {
      id: headings
      Layout.fillWidth: true
      implicitHeight: table.lineHeight
      color: Util.alpha(Commons.Color.popups.text, 0.06)
      Columns { header: true }
    }
    Item {
      Layout.fillWidth: true
      Layout.fillHeight: true
      Layout.minimumHeight: 0
      ListView {
        id: list
        width: parent.width
        // Share the spare pixels between rows instead of leaving a band above them.
        readonly property int rowCount: Math.max(1, Math.floor(parent.height / table.lineHeight))
        readonly property int rowHeight: Math.max(table.lineHeight, Math.floor(parent.height / rowCount))
        height: Math.min(parent.height, rowCount * rowHeight)
        snapMode: ListView.SnapToItem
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
          height: list.rowHeight
          width: list.width
          color: table.pickedIndex === index ? Util.alpha(Commons.Color.accent, 0.21)
               : mouse.containsMouse ? Util.alpha(Commons.Color.popups.text, 0.08) : "transparent"
          Columns { task: line.task; height: line.height }
          MouseArea {
            id: mouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            property var pressedTask: null
            acceptedButtons: Qt.LeftButton | Qt.RightButton
            onPressed: pressedTask = line.task
            onClicked: event => {
              if (!table.same(pressedTask, line.task)) return
              table.picked = line.task
              search.forceActiveFocus()
              if (event.button === Qt.RightButton) {
                table.openMenu(mapToItem(table,event.x,event.y))
              } else if (line.task.group) table.toggle(line.task)
            }
            onDoubleClicked: event => {
              if (event.button === Qt.LeftButton && table.same(pressedTask,line.task)) table.activate(line.task?.windows?.[0])
            }
          }
        }
        Column {
          anchors.centerIn: parent
          visible: !list.count
          spacing: table.gap
          Label {
            anchors.horizontalCenter: parent.horizontalCenter
            font.bold: true
            text: table.strings.t(table.sourceFeed.frame?.rows ? "empty" : table.sourceFeed.paused ? "pausedHint" : "reading")
          }
          Control {
            anchors.horizontalCenter: parent.horizontalCenter
            visible: !!table.sourceFeed.frame?.rows && (!!table.query || (table.here && !!table.current) || table.mine || table.appsOnly)
            text: table.strings.t("clearFilters")
            bordered: true
            onClicked: {
              table.here = table.prefs.apps = table.prefs.mine = false
              search.clear()
              search.forceActiveFocus()
            }
          }
        }
      }
    }
    Controls.ScrollBar {
      id: scroll
      Layout.fillWidth: true
      Layout.leftMargin: table.nameWidth
      Layout.rightMargin: table.gap
      orientation: Qt.Horizontal
      active: true
      visible: size < 1
      size: Math.min(1,table.viewport / Math.max(1,table.dataWidth))
      onPositionChanged: if (!table.syncingScroll)
        table.scrollOffset = Math.max(0, Math.min(table.maxOffset, position * table.dataWidth))
      onSizeChanged: if (!table.syncingScroll) table.setOffset(table.scrollOffset)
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
              : table.selected ? table.selected.name + (table.selected.group ? "" : "  ·  PID " + table.selected.pid)
                + (table.selected.windows?.length ? "  ·  " + table.selected.windows.map(w => w.title).join(" · ") : "")
              : table.appsOnly ? table.strings.t("apps") + "  ·  " + I18n.formatNumber(table.rows.filter(r => r.group).length)
              : table.strings.tn("count", list.count).arg(I18n.formatNumber(list.count))
        }
        Label {
          Layout.fillWidth: true
          font.pixelSize: Style.font.bodySmall
          opacity: 0.74
          text: table.sourceFeed.frame?.limited ? table.strings.t("limited")
              : table.sourceFeed.frame?.networkUnavailable ? table.strings.t("noTcp")
              : !table.selected && (table.fields.includes("rx") || table.fields.includes("tx")) ? table.strings.t("tcpHint")
              : table.appsOnly && !table.selected?.child ? table.strings.t("groupHint")
              : !table.selected ? table.strings.t("hint")
              : table.strings.t("detail").arg(table.selected.parent)
                .arg(I18n.formatNumber(table.selected.threads))
                .arg(Format.duration(I18n.formatNumber, table.selected.age))
        }
      }
      Control {
        visible: !!table.selected?.allowed
        text: table.strings.t("force")
        destructive: true
        onClicked: table.ask("force")
      }
      Control {
        visible: !!table.selected?.allowed
        enabled: !!table.selected?.allowed
        text: table.strings.t("end")
        bordered: true
        onClicked: table.ask("end")
      }
      Label {
        visible: !!table.selected && !table.selected.allowed && !table.selected.group
        text: table.strings.t("readOnly")
        opacity: 0.72
      }
    }
  }

  MouseArea {
    x: headings.x; y: headings.y
    width: headings.width
    height: list.mapToItem(table,0,list.height).y - y
    acceptedButtons: Qt.NoButton
    enabled: !table.pending && !table.contextOpen
    onWheel: event => {
      const delta = event.pixelDelta.x || event.pixelDelta.y ? event.pixelDelta : event.angleDelta
      event.accepted = scroll.visible && (!!delta.x || !!(event.modifiers & Qt.ShiftModifier))
      if (event.accepted) table.scrollBy(-(delta.x || delta.y))
    }
  }
  FocusScope {
    id: chooser
    property point point
    anchors.fill: parent
    visible: false
    onActiveFocusChanged: if (!activeFocus && visible) visible = false
    onVisibleChanged: if (!visible && table.visible) search.forceActiveFocus()
    Keys.onEscapePressed: visible = false
    Keys.onDownPressed: table.moveFocus(chooser, true)
    Keys.onUpPressed: table.moveFocus(chooser, false)
    MouseArea { anchors.fill: parent; acceptedButtons: Qt.AllButtons; onClicked: chooser.visible = false }
    Rectangle {
      x: Math.max(0, Math.min(chooser.point.x, parent.width - width))
      y: Math.max(0, Math.min(chooser.point.y, parent.height - height))
      width: Math.min(parent.width,Style.space(370))
      height: Math.min(parent.height,choices.implicitHeight + 2 * table.gap)
      color: Commons.Color.popups.background
      radius: Style.cornerRadius
      border.color: Commons.Color.accent
      Pane {
        arrows: false
        anchors.fill: parent
        anchors.margins: table.gap
        contentHeight: choices.implicitHeight
        GridLayout {
          id: choices
          width: parent.width
          columns: 2
          Label { Layout.columnSpan: 2; text: table.strings.t("columns"); font.bold: true }
          Repeater {
            model: table.prefs.fields
            Control {
              required property string modelData
              readonly property bool chosen: table.fields.includes(modelData)
              Layout.fillWidth: true
              Layout.preferredWidth: 1
              leftAlign: true
              iconText: chosen ? "󰄲" : "󰄱"
              iconColor: chosen ? Commons.Color.accent : Commons.Color.popups.text
              text: table.prefs.title(table.strings,modelData)
              Accessible.role: Accessible.CheckBox
              Accessible.checked: chosen
              onClicked: {
                table.prefs.change(modelData,0)
                if (chosen) table.setOffset(0)
              }
            }
          }
          Control {
            Layout.columnSpan: 2
            text: table.strings.t("resetColumns")
            onClicked: { table.prefs.resetColumns(); table.setOffset(0) }
          }
        }
      }
    }
  }
  FocusScope {
    id: menu
    property point point
    anchors.fill: parent
    visible: false
    onActiveFocusChanged: if (!activeFocus && visible) visible = false
    onVisibleChanged: if (!visible && table.visible) search.forceActiveFocus()
    Keys.onEscapePressed: visible = false
    Keys.onDownPressed: table.moveFocus(menu, true)
    Keys.onUpPressed: table.moveFocus(menu, false)
    MouseArea { anchors.fill: parent; acceptedButtons: Qt.AllButtons; onClicked: menu.visible = false }
    Rectangle {
      x: Math.max(0, Math.min(menu.point.x, parent.width - width))
      y: Math.max(0, Math.min(menu.point.y, parent.height - height))
      width: Math.min(parent.width, Style.space(265))
      height: Math.min(parent.height, actions.implicitHeight + 2 * table.gap)
      color: Commons.Color.popups.background
      radius: Style.cornerRadius
      border.color: Commons.Color.accent
      Pane {
        arrows: false
        anchors.fill: parent
        anchors.margins: table.gap
        contentHeight: actions.implicitHeight
        onVisibleChanged: if (visible) contentY = 0
        ColumnLayout {
          id: actions
          width: parent.width
          Label { Layout.fillWidth: true; text: table.selected?.name || ""; font.bold: true }
          TextEdit {
            Layout.fillWidth: true
            Layout.minimumWidth: 0
            visible: !!text
            text: menu.visible && table.fields.includes("command") && !table.selected?.group
              ? table.selected?.command || "" : ""
            textFormat: TextEdit.PlainText
            readOnly: true
            selectByMouse: true
            wrapMode: TextEdit.Wrap
            color: Commons.Color.popups.text
            font.family: Style.font.family
            font.pixelSize: Style.font.bodySmall
          }
          PanelSeparator { Layout.fillWidth: true }
          Repeater {
            model: menu.visible ? table.selected?.windows || [] : []
            Control {
              required property var modelData
              Layout.fillWidth: true
              enabled: !!modelData.handle
              leftAlign: true
              iconText: "󰖲"
              Layout.minimumWidth: 1
              text: table.strings.t("focusWindow") + " · " + (modelData.workspace + " " + modelData.monitor).replace(/[<>]/g,"")
              tooltipText: modelData.title.replace(/[<>]/g,"")
              onClicked: table.activate(modelData)
            }
          }
          Control {
            visible: !!table.selected?.group
            Layout.fillWidth: true
            leftAlign: true
            iconText: table.expanded.includes(table.selected?.group) ? "󰅀" : "󰅂"
            text: table.strings.t(table.expanded.includes(table.selected?.group) ? "collapseApp" : "expandApp")
            onClicked: { menu.visible = false; table.toggle(table.selected) }
          }
          TextInput { id: clipboard; visible: false }
          Control {
            visible: !table.selected?.group
            Layout.fillWidth: true
            leftAlign: true
            iconText: "󰆏"
            text: table.strings.t("copyPid")
            onClicked: {
              clipboard.text = String(table.selected.pid)
              clipboard.selectAll()
              clipboard.copy()
              menu.visible = false
            }
          }
          Control {
            Layout.fillWidth: true
            leftAlign: true
            iconText: "󰢻"
            text: table.strings.t("columns")
            onClicked: { menu.visible = false; table.configure() }
          }
          PanelSeparator { Layout.fillWidth: true; visible: !!table.selected?.allowed }
          Repeater {
            model: menu.visible && table.selected?.allowed ? ["end","force"] : []
            Control {
              required property string modelData
              Layout.fillWidth: true
              leftAlign: true
              iconText: modelData === "force" ? "󰈸" : "󰅖"
              destructive: modelData === "force"
              text: table.strings.t(modelData)
              onClicked: {
                const action = modelData
                menu.visible = false
                table.ask(action)
              }
            }
          }
        }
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
          enabled: !!table.selected?.allowed
          text: table.pending ? table.strings.t(table.pending) : ""
          destructive: true
          bordered: true
          onClicked: table.finish(true)
        }
      }
    }
  }
}
