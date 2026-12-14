pragma ComponentBehavior: Bound
import QtQuick
import Quickshell.Io

Item {
  id: feed
  required property bool full
  property var preferences: null
  property var columns: []
  property string page: full ? "processes" : "quick"
  property var history: []
  property var frame: null
  property bool paused: false
  property bool failed: false
  property bool waiting: false
  property string message: ""

  function request(payload) {
    refresh.stop()
    waiting = true
    worker.write(JSON.stringify(Object.assign({page, columns}, payload)) + "\n")
  }
  onPageChanged: {
    if (!frame || waiting || failed) return
    if (paused) paused = false
    else request({})
  }
  function remember(next) {
    const point = {
      time: next.time, cpu: next.cpu, memory: 100 * next.used / next.ram,
      disk: next.disk[0] == null ? null : next.disk[0] + next.disk[1],
      network: next.net[0] == null ? null : next.net[0] + next.net[1]
    }
    for (const gpu of next.gpus) point[gpu.id] = gpu.busy
    const recent = history.filter(p => next.time - p.time <= 60)
    if (recent.length && next.time - recent[recent.length - 1].time < 0.35) recent.pop()
    history = recent.slice(-59).concat(point)
  }
  function act(row, action) {
    if (failed || waiting || !row?.allowed) return
    request({pid: row.pid, start: row.start, name: row.name, action, reset: true})
  }
  onPausedChanged: {
    if (paused) refresh.stop()
    else if (!waiting && frame && !failed) {
      history = []
      request({reset: true})
    }
  }
  Timer {
    id: refresh
    onTriggered: feed.request({})
  }
  Timer {
    id: clearMessage
    interval: 3500
    onTriggered: feed.message = ""
  }
  Process {
    id: worker
    command: ["python3", "-I", "-B", "-S",
              decodeURIComponent(String(Qt.resolvedUrl("taskline.py")).replace(/^file:\/\//, "")),
              feed.full ? "full" : "quick"]
    stdinEnabled: true
    Component.onCompleted: running = true
    onStarted: feed.request({})
    onExited: {
      refresh.stop()
      feed.failed = true
    }
    stdout: SplitParser {
      onRead: line => {
        try {
          const next = JSON.parse(line)
          feed.waiting = false
          if (next.page !== feed.page) {
            feed.request({})
            return
          }
          if (feed.full) feed.remember(next)
          feed.frame = next
          if (next.status) {
            feed.message = next.status
            clearMessage.restart()
          }
          if (!feed.paused) {
            refresh.interval = next.cpu === null || (next.rows?.length && next.rows[0].cpu === null) ? 450
              : 1000 * ([1,2,5].includes(feed.preferences?.interval) ? feed.preferences.interval : 2)
            refresh.restart()
          }
        } catch (error) {
          feed.failed = true
          worker.running = false
        }
      }
    }
  }
}
