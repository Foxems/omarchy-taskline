import QtQuick
import qs.Commons
import qs.Commons as Commons

Canvas {
  id: trace
  required property var samples
  required property string field
  property bool compact: false
  property color ink: Commons.Color.accent
  readonly property color grid: Util.alpha(Commons.Color.popups.text, 0.10)
  readonly property bool throughput: field === "network" || field === "disk"
  readonly property real ceiling: throughput ? Math.max(1, ...samples.map(p => p[field] || 0)) : 100
  onSamplesChanged: requestPaint()
  onFieldChanged: requestPaint()
  onInkChanged: requestPaint()
  onGridChanged: requestPaint()
  onPaint: {
    const ctx = getContext("2d")
    ctx.clearRect(0, 0, width, height)
    if (!compact) {
      ctx.strokeStyle = grid
      ctx.lineWidth = 1
      ctx.beginPath()
      for (let i = 0; i <= 12; i++) {
        const x = Math.floor((width - 1) * i / 12) + 0.5
        ctx.moveTo(x, 0)
        ctx.lineTo(x, height)
      }
      for (let i = 0; i <= 4; i++) {
        const y = Math.floor((height - 1) * i / 4) + 0.5
        ctx.moveTo(0, y)
        ctx.lineTo(width, y)
      }
      ctx.stroke()
    }
    if (!samples.length) return
    const end = samples[samples.length - 1].time
    const span = Math.max(2, end - samples[0].time)
    let first = -1, x = 0, y = 0
    ctx.beginPath()
    for (const sample of samples) {
      const value = sample[field]
      if (value == null) continue
      x = 1 + (width - 2) * (1 - (end - sample.time) / span)
      y = height - 1 - (height - 2) * Math.min(1, value / ceiling)
      if (first < 0) {
        first = x
        ctx.moveTo(x, y)
      } else ctx.lineTo(x, y)
    }
    if (first < 0) return
    ctx.strokeStyle = ink
    ctx.lineWidth = compact ? 1.5 : 2
    ctx.stroke()
    ctx.lineTo(x, height)
    ctx.lineTo(first, height)
    ctx.closePath()
    ctx.fillStyle = Util.alpha(ink, 0.16)
    ctx.fill()
    ctx.fillStyle = ink
    ctx.fillRect(x - 2, y - 2, 4, 4)
  }
}
