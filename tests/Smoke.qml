import QtQuick
import QtTest
import Quickshell
import Quickshell.Io
import qs.Commons
import qs.Commons as Commons
import "plugin" as Plugin
import "plugin/Applications.js" as Apps
import "plugin/Format.js" as Format

ShellRoot {
  id: host
  Translations { id: catalog; directory: Qt.resolvedUrl("plugin/i18n") }
  TestEvent { id: events }
  Plugin.Trace {
    id: startupTrace
    field: "cpu"
    compact: true
    samples: [{time: 0, cpu: null}, {time: 0.45, cpu: 12}]
  }
  FloatingWindow {
    visible: true
    implicitWidth: 1416
    implicitHeight: 660
    Rectangle {
      id: canvas
      anchors.fill: parent
      color: Commons.Color.popups.background
      Plugin.QuickView {
        id: quick
        x: 1060; y: 16
        width: 337
        height: implicitHeight
        strings: catalog
      }
      Plugin.Dashboard {
        id: manager
        x: 16; y: 16
        width: Number(Quickshell.env("TEST_WIDTH")) || 1026
        height: Number(Quickshell.env("TEST_HEIGHT")) || implicitHeight
      }
    }
    function render(name = manager.section) {
      const path = Quickshell.env("TEST_SHOT")
      if (path) {
        const output = path + "-" + name + ".png"
        canvas.grabToImage(result => result.saveToFile(output))
      }
    }
    id: win
  }
  Process {
    id: killer
    command: ["pkill","-P",String(Quickshell.processId),"-f","taskline.py full$"]
  }
  function check(ok, why) {
    if (!ok) throw Error(why)
  }
  function find(item, predicate) {
    if (predicate(item)) return item
    for (const child of item.children) {
      const found = find(child, predicate)
      if (found) return found
    }
    return null
  }
  Timer {
    interval: 120
    running: true
    repeat: true
    property int step: 0
    property bool captured: false
    property bool firstFrame: true
    property int shortcutStep: 0
    property int columnStep: 0
    property bool crashed: false
    property real savedManagerWidth: 0
    property int frozenCount: 0
    property var frozenFrame: null
    onTriggered: {
      try {
        if (firstFrame && manager.dataNow) {
          firstFrame = false
          win.render("opening")
          check(!startupTrace.ready, "one usable rate must not draw a graph")
          startupTrace.samples = startupTrace.samples.concat({time:0.9,cpu:20})
          check(startupTrace.ready && Math.abs(startupTrace.span - 0.45) < 0.001, "first full-width interval")
        }
        if (step === 0 && (manager.dataNow?.cpu == null || quick.dataNow?.cpu == null)) return
        const table = find(manager, item => item instanceof Plugin.Processes)
        if (step >= 2 && step <= 6) {
          check(manager.section === ["cpu","memory","gpu","disk","network"][step-2], "page shortcut")
          if (manager.dataNow.page !== manager.section) return
          if (!captured) {
            check(!manager.dataNow.rows, "no process scan on performance pages")
            if (manager.section === "cpu") check(manager.dataNow.logical.length > 0, "logical CPU counters")
            if (manager.section === "disk") {
              const view = find(manager, item => item instanceof Plugin.Performance)
              check(view && view.ready && Array.isArray(manager.dataNow.volumes), "storage data")
              view.showVolumes = true
            }
            if (manager.section === "gpu" && manager.dataNow.gpus.length > 1) {
              manager.gpuIndex = 1
              check(manager.gpu.id === manager.dataNow.gpus[1].id, "GPU selection")
            }
            win.render()
            captured = true
          } else {
            manager.go(["memory", "gpu", "disk", "network", "processes"][step++ - 2])
            captured = false
          }
          return
        }
        switch (step++) {
        case 0:
          check(["10","2","1","2, 11","2, 4"].sort(Apps.compareLists).join("|") === "1|2|2, 4|2, 11|10", "numeric workspace sorting")
          const icons = Apps.iconIndex([{id:"org.valve.Steam",command:["/usr/bin/steam"],icon:"steam"}])
          check(Apps.iconFor(icons,"steamwebhelper") === "steam", "worker icon")
          const mixedIcons = Apps.iconIndex([
            {id:"other.app",command:["/usr/bin/demo"],icon:"wrong"},
            {id:"Demo",icon:"right"},
            {id:"another.app",command:["/usr/bin/Demo"],icon:"wrong2"}
          ])
          check(Apps.iconFor(mixedIcons,"demo") === "right", "mixed-case icon id priority")
          const footer = find(manager,item => item.objectName === "sidebarFooter")
          check(manager.compact || Math.abs(footer.y + footer.height - footer.parent.height) < 1, "anchored sidebar actions")
          const appRows = [
            {pid:1,uid:1,start:1,cpu:2,rss:30,threads:1,allowed:true},
            {pid:2,parent:1,uid:1,start:2,cpu:4,rss:10,threads:2},
            {pid:3,parent:1,uid:2,start:3,cpu:5,rss:20,threads:3}
          ]
          const grouped = Apps.group(appRows,new Map([[1,[{id:"demo",workspace:"2"}]]]),["1:demo"],()=>true,()=>0)
          check(grouped.length === 3 && grouped[0].cpu === 6 && grouped[0].rss === 40 && !grouped[0].allowed, "app totals and ownership")
          check(!quick.dataNow.rows && table.rows.length > 0, "quick and full modes")
          const plain = (v, d = 0) => v.toFixed(d)
          check(Format.size(plain,1023.7 * 1048576) === "1.0 GiB" && Format.size(plain,1023) === "1023 B"
            && Format.size(plain,99.97 * 1048576) === "100 MiB" && Format.percent(plain,0.996) === "1.0%", "rounding at unit edges")
          check(["30 s","1 min","1 min 5 s","15 min"].join() === [30,60,65,900].map(s => Format.span(plain,s)).join(), "time spans")
          let opened = ""
          const note = section => opened = section
          quick.expand.connect(note)
          const memory = find(quick,item => item.metric === "memory")
          events.mouseClick(memory,12,8,Qt.LeftButton,0,0)
          check(opened === "memory","quick reading opens its page")
          quick.expand.disconnect(note)
          manager.forceActiveFocus()
          win.render()
          break
        case 1:
          events.keyClick(Qt.Key_2, Qt.ControlModifier, 0)
          break
        case 7:
          if (!table?.rows?.length) { step--; return }
          check(table.sourceFeed.points.length >= 3, "fast page changes keep history")
          table.sourceFeed.paused = true
          frozenCount = table.sourceFeed.points.length
          frozenFrame = table.sourceFeed.frame
          events.keyClick(Qt.Key_Down, 0, 0)
          check(table.selected, "keyboard selection")
          const old = table.selected.pid
          table.sortBy("rss")
          check(table.selected.pid === old, "selection survives sorting")
          events.keyClick(Qt.Key_F, Qt.ControlModifier, 0)
          events.keyClick(Qt.Key_Q, 0, 0)
          check(table.query === "q", "focus and search")
          events.keyClick(Qt.Key_Escape, 0, 0)
          check(!table.query, "clear search")
          table.prefs.apps = true
          check(table.rows.every(r => table.windows.has(r.pid)), "window owners only")
          if (Quickshell.env("TEST_LIVE_APPS") === "1")
            check(table.rows.length > 0 && table.rows.length < manager.dataNow.rows.length, "live Hyprland windows")
          break
        case 8:
          win.render("apps")
          break
        case 9:
          table.prefs.apps = false
          table.sourceFeed.frame = {ram: 1024, rows: [
            {name:"<b>test</b>", command:"demo --flag <b>test</b>", pid:22, start:17, user:"a", state:"R", cpu:25, rss:20, allowed:true, threads:1, age:2, parent:1}
          ]}
          break
        case 10: {
          const header = key => find(table,item => item.header === true && item.field === key)
          const cpu = header("cpu")
          if (columnStep++ === 0) {
            events.mouseClick(cpu,12,12,Qt.RightButton,0,0)
            check(table.contextOpen && manager.section === "processes","header chooser")
            step--
            return
          }
          if (columnStep === 2) {
            const command = find(table,item => item.modelData === "command" && item.chosen === false)
            events.mouseClick(command,12,12,Qt.LeftButton,0,0)
            check(table.fields[0] === "command" && table.contextOpen,"add command line")
            events.keyClick(Qt.Key_Escape,0,0)
            step--
            return
          }
          if (columnStep === 3) {
            const cmd = header("command")
            check(find(table,item => item.field === "command" && item.text === "demo --flag <b>test</b>"
              && item.textFormat === Text.PlainText),"command rendered literally")
            events.mouseWheel(cmd,12,12,Qt.NoButton,Qt.ShiftModifier,0,-120,0)
            check(table.offset > 0,"horizontal scroll")
            events.mouseWheel(table,20,cmd.mapToItem(table,0,12).y + table.lineHeight + table.gap,Qt.NoButton,Qt.ShiftModifier,0,120,0)
            check(table.offset === 0,"scroll back over rows")
            const scrollTarget = Math.min(40, Math.floor(table.maxOffset / 2))
            table.scrollBy(scrollTarget)
            const offsetBefore = table.offset
            const cmdEdge = cmd.width - 2
            const cmdRightBefore = cmd.mapToItem(table,cmd.width,0).x
            const scrollNameBefore = table.nameWidth
            check(offsetBefore === scrollTarget && scrollTarget > 0,"scrolled before resizing")
            events.mousePress(cmd,cmdEdge,12,Qt.LeftButton,0,0)
            events.mouseMove(cmd,cmdEdge+40,12,0,Qt.LeftButton,0)
            check(table.prefs.widths.command > 360,"resize scrolled command column")
            check(table.offset === offsetBefore,"resize preserves pixel scroll offset")
            check(Math.abs(table.nameWidth - scrollNameBefore) < 0.5,"name column stable during scrolled resize")
            check(Math.abs(cmd.mapToItem(table,cmd.width,0).x - (cmdRightBefore + 40)) <= 2,"scrolled resize edge tracks pointer")
            events.mouseRelease(cmd,cmdEdge+40,12,Qt.LeftButton,0,0)
            check(table.offset === offsetBefore,"pixel scroll offset preserved after resize")
            table.scrollBy(-offsetBefore)
            events.mouseClick(cmd,12,12,Qt.RightButton,0,0)
            step--
            return
          }
          if (columnStep === 4) {
            const reset = find(table,item => item.text === catalog.t("resetColumns"))
            if (!reset.activeFocus) {
              reset.forceActiveFocus()
              columnStep--
              step--
              return
            }
            const pane = find(table,item => item instanceof Plugin.Pane && item.visible)
            check(reset.mapToItem(pane,0,reset.height).y <= pane.height + 1,"focused control scrolls into view")
            events.mouseClick(reset,12,12,Qt.LeftButton,0,0)
            check(table.prefs.order === table.prefs.defaults && table.sourceFeed.paused,"reset columns only")
            events.keyClick(Qt.Key_Escape,0,0)
            step--
            return
          }
          if (columnStep === 5) {
            const edge = cpu.width - 2
            events.mouseClick(cpu,edge,12,Qt.LeftButton,0,0)
            check(table.pinnedNameWidth === -1 && table.prefs.sizes === "{}","resize handle click does not pin")
            const nameBefore = table.nameWidth
            const cpuRightBefore = cpu.mapToItem(table,cpu.width,0).x
            events.mousePress(cpu,edge,12,Qt.LeftButton,0,0)
            events.mouseMove(cpu,edge+18,12,0,Qt.LeftButton,0)
            check(table.prefs.widths.cpu > 90,"resize header edge")
            check(Math.abs(table.nameWidth - nameBefore) < 0.5,"name column stays stable while resizing")
            check(Math.abs(cpu.mapToItem(table,cpu.width,0).x - (cpuRightBefore + 18)) <= 2,"resize edge tracks pointer")
            events.mouseRelease(cpu,edge+18,12,Qt.LeftButton,0,0)
            check(Math.abs(table.nameWidth - nameBefore) < 0.5,"name column does not jump on release")
            check(Math.abs(cpu.mapToItem(table,cpu.width,0).x - (cpuRightBefore + 18)) <= 2,"resize edge does not jump on release")
            savedManagerWidth = manager.width
            manager.width = savedManagerWidth < 700 ? 1026 : 520
            step--
            return
          }
          if (columnStep === 6) {
            check(table.pinnedNameWidth === -1
              && Math.abs(table.nameWidth - Math.max(table.minNameWidth, table.width - table.gap - table.dataWidth)) < 0.5,
              "responsive layout updates name column")
            manager.width = savedManagerWidth
            step--
            return
          }
          if (columnStep === 7) {
            const target = cpu.width + header("rss").width * 0.7
            events.mousePress(cpu,12,12,Qt.LeftButton,0,0)
            events.mouseMove(cpu,target,12,0,Qt.LeftButton,0)
            events.mouseRelease(cpu,target,12,Qt.LeftButton,0,0)
            check(table.fields[1] === "cpu" && table.sortKey === "cpu" && table.descending,"drag without sorting")
            step--
            return
          }
          if (columnStep === 8) {
            const edge = cpu.width - 2
            events.mousePress(cpu,edge,12,Qt.LeftButton,0,0)
            events.mouseMove(cpu,edge+12,12,0,Qt.LeftButton,0)
            events.mouseRelease(cpu,edge+12,12,Qt.LeftButton,0,0)
            table.sortBy("pid")
            check(table.prefs.widths.cpu > 90 && table.pinnedNameWidth >= 0 && table.sortKey === "pid" && !table.descending,"changed column state before reset")
            table.prefs.resetColumns()
            check(table.prefs.order === table.prefs.defaults && table.prefs.sizes === "{}"
              && table.prefs.sort === "cpu" && table.prefs.descending && table.pinnedNameWidth === -1,"reset restores column defaults")
            step--
            return
          }
          events.mouseClick(cpu,12,12,Qt.LeftButton,0,0)
          check(!table.descending,"click still sorts")
          const cell = find(manager, item => item.text === "<b>test</b>" && item.textFormat === Text.PlainText)
          check(cell, "plain process name")
          events.mouseClick(cell,12,12,Qt.RightButton,Qt.NoModifier,0)
          check(table.contextOpen && table.selected?.pid === 22,"right click selects the intended row")
          break
        }
        case 11:
          win.render("context")
          break
        case 12:
          events.keyClick(Qt.Key_Escape,0,0)
          check(!table.contextOpen,"dismiss context menu")
          table.step(1)
          table.ask("force")
          check(table.pending === "force", "confirm before force quit")
          events.keyClick(Qt.Key_Escape, 0, 0)
          check(!table.pending, "cancel action")
          events.keyClick(Qt.Key_Delete, 0, 0)
          check(table.pending === "end", "Delete asks before ending")
          events.keyClick(Qt.Key_Escape, 0, 0)
          table.filterBy("te")
          table.step(1)
          events.keyClick(Qt.Key_Home, 0, 0)
          events.keyClick(Qt.Key_Delete, 0, 0)
          check(!table.pending && table.query === "e", "Delete still edits the search")
          events.keyClick(Qt.Key_Escape, 0, 0)
          table.step(1)
          events.keyClick(Qt.Key_Menu, 0, 0)
          check(table.contextOpen, "menu key")
          events.keyClick(Qt.Key_Down, 0, 0)
          const copy = find(table, item => item.text === catalog.t("copyPid"))
          check(copy.activeFocus, "arrow keys walk the menu")
          events.keyClick(Qt.Key_Up, 0, 0)
          check(table.contextOpen && !copy.activeFocus, "arrow keys stay in the menu")
          events.keyClick(Qt.Key_Escape, 0, 0)
          table.sourceFeed.waiting = true
          table.sourceFeed.act(table.selected, "end")
          check(table.sourceFeed.queued?.pid === 22 && table.sourceFeed.queued.action === "end", "confirmed action waits for the sample in flight")
          table.sourceFeed.queued = null
          table.sourceFeed.waiting = false
          table.ask("end")
          table.sourceFeed.frame = {ram: 1024, rows: [Object.assign({}, table.selected, {start: 18})]}
          check(!table.selected && !table.pending, "reused PID cancels confirmation")
          const gRow = {group:"1:demo", pid:1, command:"aaa", state:"A", parent:0, nice:-20}
          const pRow = {pid:99, command:"zzz", state:"Z", parent:50, nice:19}
          for (const field of ["command","pid","state","parent","nice"]) {
            check(table.displayValue(gRow, field) === null, "hidden group field " + field)
            check(table.compareRows(gRow, pRow, field, false) > 0, "group sorts after plain asc on " + field)
            check(table.compareRows(gRow, pRow, field, true) > 0, "group sorts after plain desc on " + field)
          }
          const groupedWs = Apps.group(
            [
              {pid:1,uid:1,start:1,cpu:1,rss:10,threads:1,command:"a",state:"R",parent:0,nice:0},
              {pid:2,uid:2,start:1,cpu:1,rss:10,threads:1,command:"b",state:"S",parent:1,nice:5}
            ],
            new Map([[1,[{id:"g1",workspace:""}]],[2,[{id:"g2",workspace:"2"}]]]),
            [], ()=>true, (a,b) => table.compareRows(a,b,"workspace",false)
          )
          check(groupedWs[0].group === "2:g2" && groupedWs[1].group === "1:g1", "empty group workspace sorts last")
          table.prefs.change("command", 0)
          table.sourceFeed.frame = {ram: 1024, rows: [
            {name:"empty", command:"", user:"", state:"", pid:1, start:1, cpu:10, rss:10, allowed:true, threads:1, age:1, parent:0},
            {name:"null", command:null, user:null, state:null, pid:2, start:1, cpu:10, rss:10, allowed:true, threads:1, age:1, parent:0},
            {name:"alpha", command:"alpha", user:"a", state:"R", pid:3, start:1, cpu:10, rss:10, allowed:true, threads:1, age:1, parent:0},
            {name:"beta", command:"beta", user:"b", state:"S", pid:4, start:1, cpu:10, rss:10, allowed:true, threads:1, age:1, parent:0}
          ]}
          table.sortBy("command")
          check(table.rows.map(r => r.name).join(",") === "alpha,beta,empty,null", "empty and null sort last ascending")
          table.sortBy("command")
          check(table.rows.map(r => r.name).join(",") === "beta,alpha,empty,null", "empty and null sort last descending")
          if (!table.current) {
            table.here = true
            check(table.rows.length === 4, "here filter ignored without current workspace")
            table.here = false
          }
          table.prefs.resetColumns()
          table.sourceFeed.frame = frozenFrame
          manager.go("settings")
          break
        case 13: {
          check(manager.paused && table.sourceFeed.points.length === frozenCount, "Settings preserves pause and graph history")
          const options = find(manager,item => item instanceof Plugin.Options)
          check(options && !options.shortcutMessage, "settings and shortcut helper")
          if (!options.shortcutState || options.changing) { step--; return }
          const shortcut = find(options,item => item.objectName === "tasklineShortcut")
          check(shortcut.checked === (shortcutStep === 1), "shortcut state matches the file")
          if (shortcutStep < 2) {
            events.mouseClick(shortcut,shortcut.width/2,shortcut.height/2,Qt.LeftButton,Qt.NoModifier,0)
            shortcutStep++
            step--
            return
          }
          manager.preferences.interval = 5
          const reset = find(options,item => item.objectName === "resetSettings")
          reset.clicked()
          check(options.resetArmed && manager.preferences.interval === 5, "reset asks first")
          reset.clicked()
          check(!options.resetArmed && manager.preferences.interval === 2, "reset settings")
          manager.preferences.change("threads",0)
          check(manager.preferences.columns[0] === "threads", "show column")
          manager.preferences.icons = false
          manager.preferences.resize("threads",12)
          check(manager.preferences.widths.threads > 90, "resize column")
          break
        }
        case 14:
          win.render()
          break
        case 15:
          manager.openSearch("Firefox")
          check(manager.paused && table.sourceFeed.points.length === frozenCount, "return to paused table")
          check(table.query === "firefox", "Switchboard process search")
          table.filterBy("no-such-test-app-324173")
          break
        case 16:
          win.render("empty")
          break
        case 17:
          manager.openSearch("startup")
          break
        case 18:
        case 20: {
          const admin = find(manager,item => item instanceof Plugin.Manage)
          check(admin && admin.startup === (step === 19), "management navigation")
          if (!admin.loaded) { step--; return }
          check(!admin.message,"management helper")
          const serviceList = find(admin,item => item.objectName === "serviceList")
          if (serviceList.count) {
            check(serviceList.rowHeight >= Style.space(44), "usable service row")
            const last = serviceList.itemAtIndex(Math.min(serviceList.count,serviceList.rowCount)-1)
            check(last && last.y + last.height <= serviceList.height + 1, "whole service rows")
          }
          win.render()
          if (admin.startup) {
            admin.appsOnly = true
            check(admin.filtered.every(r => !r.id.endsWith(".service")), "separate startup apps from services")
            const row = admin.rows.find(r => r.id === "xdg:taskline-test.desktop")
            check(row?.actions[0] === "disable","startup discovery")
            admin.ask(row,row.actions[0])
            manager.go("cpu")
            check(manager.section === "startup","protect confirmation")
            admin.finish(false)
          }
          break
        }
        case 19:
          manager.go("services")
          break
        case 21:
          table.sourceFeed.paused = false
          manager.go("battery")
          break
        case 22:
          if (table.sourceFeed.waiting) { step--; return }
          table.sourceFeed.paused = true
          table.sourceFeed.frame = Object.assign({},manager.dataNow,{
            page:"battery",batteries:[{id:"BAT0",charge:70,health:92,status:"Discharging",watts:10,remaining:3600,
            energy:true,full:46000000,design:50000000,cycles:125}]
          })
          break
        case 23:
          const battery = find(manager,item => item.objectName === "tab-battery")
          const tools = find(manager,item => item.objectName === "sidebarFooter")
          check(battery && battery.visible && battery.height > 0, "battery tab")
          if (!manager.compact)
            check(battery.mapToItem(tools,0,battery.height).y <= 0, "battery fits above pinned tools")
          else check(battery.parent.height <= Style.space(62),"compact navigation fits two rows")
          win.render()
          break
        case 24:
          table.sourceFeed.paused = false
          manager.go("processes")
          killer.running = true
          break
        case 25: {
          if (!crashed) {
            if (table) { step--; return }
            crashed = true
            const failure = find(manager,item => item instanceof Plugin.Failure)
            check(failure?.visible && !table,"failure page")
            win.render("failed")
            step--
            return
          }
          if (!table) {
            find(manager,item => item instanceof Plugin.Failure).retry()
            step--
            return
          }
          if (!manager.dataNow?.rows) { step--; return }
          check(table.rows.length > 0,"readings return after a retry")
          break
        }
        case 26:
          console.log("Taskline smoke passed")
          Qt.quit()
        }
      } catch (error) {
        console.warn(error)
        Qt.quit()
      }
    }
  }
}
