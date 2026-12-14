pragma ComponentBehavior: Bound
import QtQuick
import Quickshell.Io

Item {
  id: feed
  required property bool full
  property var frame: null
  property bool paused: false
  property bool failed: false
  property bool waiting: false
  property string message: ""

  function request(payload) {
    refresh.stop()
    waiting = true
    worker.write(JSON.stringify(payload) + "\n")
  }
  function act(row, action) {
    if (failed || waiting || !row?.allowed) return
    request({pid: row.pid, start: row.start, name: row.name, action, reset: true})
  }
  onPausedChanged: {
    if (paused) refresh.stop()
    else if (!waiting && frame && !failed) request({reset: true})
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
          feed.frame = next
          if (next.status) {
            feed.message = next.status
            clearMessage.restart()
          }
          if (!feed.paused) {
            refresh.interval = next.cpu === null ? 450 : 2000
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
