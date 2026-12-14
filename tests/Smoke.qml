import QtQuick
import QtTest
import Quickshell
import qs.Commons
import qs.Commons as Commons
import "plugin" as Plugin

ShellRoot {
  id: host
  Translations { id: catalog; directory: Qt.resolvedUrl("plugin/i18n") }
  TestEvent { id: events }
  FloatingWindow {
    visible: true
    implicitWidth: 1200
    implicitHeight: 660
    Rectangle {
      id: canvas
      anchors.fill: parent
      color: Commons.Color.popups.background
      Plugin.Dashboard {
        id: quick
        x: 845; y: 16
        width: 325
        height: implicitHeight
        full: false
        strings: catalog
      }
      Plugin.Dashboard {
        id: manager
        x: 16; y: 16
        width: 805
        height: implicitHeight
        full: true
        strings: catalog
      }
    }
    function render() {
      const path = Quickshell.env("TEST_SHOT")
      if (path) canvas.grabToImage(result => result.saveToFile(path))
    }
    id: win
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
    onTriggered: {
      try {
        if (step === 0 && (manager.dataNow?.cpu == null || quick.dataNow?.cpu == null)) return
        const table = find(manager, item => item instanceof Plugin.Processes)
        switch (step++) {
        case 0:
          check(!quick.dataNow.rows && table.rows.length > 0, "quick and full modes")
          manager.forceActiveFocus()
          win.render()
          break
        case 1:
          table.sourceFeed.paused = true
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
          table.appsOnly = true
          check(table.rows.every(r => table.windows.has(r.pid)), "window owners only")
          if (Quickshell.env("TEST_LIVE_APPS") === "1")
            check(table.rows.length > 0 && table.rows.length < manager.dataNow.rows.length, "live Hyprland windows")
          table.appsOnly = false
          table.sourceFeed.frame = {ram: 1024, rows: [
            {name:"<b>test</b>", pid:22, start:17, user:"a", state:"R", cpu:25, rss:20, allowed:true, threads:1, age:2, parent:1}
          ]}
          break
        case 2:
          check(find(manager, item => item.text === "<b>test</b>" && item.textFormat === Text.PlainText), "plain process name")
          table.step(1)
          table.ask("force")
          check(table.pending === "force", "confirm before force quit")
          events.keyClick(Qt.Key_Escape, 0, 0)
          check(!table.pending, "cancel action")
          table.ask("end")
          table.sourceFeed.frame = {ram: 1024, rows: [Object.assign({}, table.selected, {start: 18})]}
          check(!table.selected && !table.pending, "reused PID cancels confirmation")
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
