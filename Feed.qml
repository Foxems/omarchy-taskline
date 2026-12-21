pragma ComponentBehavior: Bound
import QtQuick
import Quickshell.Io

Item {
  id: feed
  required property bool full
  property var preferences: null
  property var columns: []
  property string page: full ? "processes" : "quick"
  property var points: []
  readonly property var history: {
    const span = [30,60,300,900].includes(preferences?.seconds) ? preferences.seconds : 60
    return points.filter(p => points[points.length - 1].time - p.time <= span)
  }
  property var frame: null
  property bool paused: false
  property bool failed: false
  property bool waiting: false
  property bool resetPending: false
  property var queued: null
  property string message: ""

  function request(payload) {
    refresh.stop()
    waiting = true
    worker.write(JSON.stringify(Object.assign({page, columns}, payload)) + "\n")
  }
  onPageChanged: {
    if (frame && !waiting && !failed && !paused) request({})
  }
  function remember(next) {
    const point = {
      time: next.time, cpu: next.cpu, memory: 100 * next.used / next.ram,
      diskIn: next.disk[0], diskOut: next.disk[1], networkIn: next.net[0], networkOut: next.net[1],
      disk: next.disk[0] == null ? null : next.disk[0] + next.disk[1],
      network: next.net[0] == null ? null : next.net[0] + next.net[1]
    }
    for (const gpu of next.gpus) point[gpu.id] = gpu.busy
    const recent = points.filter(p => next.time - p.time <= 900)
    // Rapid tab switches must not keep replacing the last sample forever.
    if (recent.length && next.time - recent[recent.length - 1].time < 0.35) return
    points = recent.slice(-900).concat(point)
  }
  function act(row, action) {
    if (failed || !row?.allowed) return
    const payload = {pid: row.pid, start: row.start, name: row.name, action}
    if (waiting) queued = payload
    else request(payload)
  }
  function retry() {
    if (!failed || worker.running) return
    failed = waiting = resetPending = false
    queued = frame = null
    points = []
    worker.running = true
  }
  readonly property string optional: columns.slice().sort().join()
  // Fill a newly shown column now instead of at the next interval.
  onOptionalChanged: if (frame && page === "processes" && !waiting && !failed && !paused) request({})
  onPausedChanged: {
    if (paused) {
      refresh.stop()
      resetPending = false
    } else if (frame && !failed) {
      points = []
      if (waiting) resetPending = true
      else request({reset: true})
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
    // A missing python3 never starts, so it never reports an exit either.
    onRunningChanged: if (!running) {
      refresh.stop()
      feed.failed = true
    }
    stdout: SplitParser {
      onRead: line => {
        try {
          const next = JSON.parse(line)
          feed.waiting = false
          if (next.status) {
            feed.message = next.status
            clearMessage.restart()
          }
          const action = feed.queued
          if (feed.resetPending || action) {
            const reset = feed.resetPending ? {reset: true} : {}
            feed.resetPending = false
            feed.queued = null
            feed.request(Object.assign(reset, action))
            return
          }
          if (feed.paused && feed.frame) return
          if (feed.full && !feed.paused) feed.remember(next)
          if (next.page !== feed.page && !feed.paused) {
            feed.request({})
            return
          }
          feed.frame = next
          if (!feed.paused) {
            // Get two real rate measurements before settling into the chosen cadence.
            refresh.interval = next.status || next.cpu === null || (feed.full && feed.points.length < 3)
              || (next.rows?.length && next.rows[0].cpu === null) ? 450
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
