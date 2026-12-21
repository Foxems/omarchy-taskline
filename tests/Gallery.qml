import QtQuick
import Quickshell
import qs.Commons
import qs.Commons as Commons
import "plugin" as Plugin

ShellRoot {
  id: host
  readonly property var pages: ["apps","cpu","memory","gpu","disk","network","battery","startup","services","settings"]
  property int step: 0
  property bool settled: false
  Translations { id: catalog; directory: Qt.resolvedUrl("plugin/i18n") }
  component Frame: Rectangle {
    default property alias content: card.data
    color: Qt.darker(Commons.Color.popups.background,1.4)
    Rectangle {
      id: card
      anchors.fill: parent
      anchors.margins: 16
      color: Commons.Color.popups.background
      border.width: 2
      border.color: Commons.Color.popups.border
    }
  }
  FloatingWindow {
    visible: true
    implicitWidth: 1500
    implicitHeight: 678
    Frame {
      id: full
      width: 1092; height: 678
      Plugin.Dashboard { id: manager; anchors.fill: parent; anchors.margins: 17 }
    }
    Frame {
      id: small
      x: 1094
      width: 402; height: quick.implicitHeight + 66
      Plugin.QuickView { id: quick; anchors.fill: parent; anchors.margins: 17; strings: catalog }
    }
  }
  function find(item, predicate) {
    if (predicate(item)) return item
    for (const child of item.children) {
      const found = find(child, predicate)
      if (found) return found
    }
    return null
  }
  // A minute of history that ends at the sampled reading.
  function history(end) {
    const wave = (i, a, b) => 0.5 + 0.3 * Math.sin(i / a) + 0.2 * Math.sin(i / b)
    return Array.from({length: 30}, (_, k) => {
      const i = k + 1, last = i === 30, rise = i / 30
      const p = {time: end - 60 + 2 * i, cpu: last ? 46.8 : 18 + 34 * wave(i,2.4,0.9) * (0.5 + rise), memory: last ? 41.9 : 39.5 + 2.4 * rise,
        card1: last ? 71 : 22 + 55 * rise * (0.75 + 0.4 * wave(i,3,1.2)),
        diskIn: (last ? 20.7 : i % 7 === 0 ? 24 : 3 + 3 * wave(i,1,3)) * 1048576, diskOut: (last ? 5.5 : 2 + 3 * wave(i,1.4,2)) * 1048576,
        networkIn: (last ? 4.4 : 6 * wave(i,2.2,1.1)) * 1048576, networkOut: (last ? 0.16 : 0.2 + 0.5 * wave(i,1.7,3)) * 1048576}
      p.disk = p.diskIn + p.diskOut
      p.network = p.networkIn + p.networkOut
      return p
    })
  }
  Timer {
    interval: 700
    running: true
    repeat: true
    onTriggered: {
      const table = host.find(manager, item => item instanceof Plugin.Processes)
      if (!manager.dataNow || !quick.dataNow || !host.step && !table.rows.length) return
      const page = host.pages[host.step]
      if (page && !host.settled) {
        if (page === "apps") {
          table.prefs.order = "cpu,rss,workspace,io,gpu"
          table.prefs.apps = true
          if (table.rows.length) table.toggle(table.rows.find(r => r.name === "Brave") || table.rows[0])
        } else manager.go(page)
        host.settled = true
        return
      }
      table.sourceFeed.points = host.history(manager.dataNow.time)
      const shot = page ? full : small
      const name = page || "quick"
      Qt.callLater(() => shot.grabToImage(result => {
        result.saveToFile(Quickshell.env("SHOTS") + "/" + name + ".png")
        if (!page) { console.log("Gallery ready"); Qt.quit() }
      }))
      if (!page) running = false
      host.settled = false
      host.step++
    }
  }
}
