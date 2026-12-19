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
  readonly property bool split: throughput && !compact
  readonly property color secondary: Commons.Color.popups.text
  // Rate counters need a baseline. Only measured points belong on the time axis.
  readonly property var points: samples.filter(p => p[field] != null)
  readonly property real startTime: points.length ? points[0].time : 0
  readonly property real endTime: points.length ? points[points.length - 1].time : 0
  readonly property real span: points.length > 1 ? endTime - startTime : 0
  readonly property bool ready: span > 0
  readonly property real padX: compact ? 1 : 2
  readonly property real plotWidth: Math.max(0, width - padX * 2)
  function xFor(time) {
    return padX + (span > 0 ? plotWidth * (1 - (endTime - time) / span) : 0)
  }
  function timeAt(px) {
    if (plotWidth <= 0) return endTime
    const ratio = Math.max(0, Math.min(1, (px - padX) / plotWidth))
    return endTime - span * (1 - ratio)
  }
  readonly property var hovered: {
    if (!probe.hovered || !ready) return null
    const t = timeAt(probe.point.position.x)
    return points.reduce((a,b) => Math.abs(a.time-t) < Math.abs(b.time-t) ? a : b)
  }
  HoverHandler { id: probe; enabled: !trace.compact }
  Rectangle {
    visible: !!trace.hovered
    height: parent.height
    width: 1
    color: trace.secondary
    x: trace.hovered ? Math.max(0, Math.min(parent.width - width, trace.xFor(trace.hovered.time) - width / 2)) : 0
  }
  readonly property real ceiling: throughput ? Math.max(1, ...points.map(p => p[field])) : 100
  onWidthChanged: requestPaint()
  onHeightChanged: requestPaint()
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
    if (!ready) {
      if (compact) {
        const h = Style.space(3)
        const y = Math.round((height-h)/2)
        ctx.fillStyle = Util.alpha(ink,0.18)
        ctx.fillRect(0,y,width,h)
        if (!throughput && points.length) {
          ctx.fillStyle = ink
          ctx.fillRect(0,y,width * Math.min(1,points[0][field]/100),h)
        }
      }
      return
    }
    if (split) {
      plot(ctx, field + "Out", secondary)
      plot(ctx, field + "In", ink)
    } else plot(ctx,field,ink)
  }
  function plot(ctx, key, tint) {
    let run = [], last = null
    const inset = compact ? 3 : 2
    function flush() {
      if (run.length > 1) {
        ctx.beginPath()
        ctx.moveTo(run[0].x, run[0].y)
        for (let i = 1; i < run.length; i++) ctx.lineTo(run[i].x, run[i].y)
        ctx.strokeStyle = tint
        ctx.lineWidth = compact ? 1.5 : 2
        ctx.stroke()
        ctx.lineTo(run[run.length - 1].x, height)
        ctx.lineTo(run[0].x, height)
        ctx.closePath()
        ctx.fillStyle = Util.alpha(tint, split ? 0.07 : 0.16)
        ctx.fill()
      }
      run = []
    }
    for (const sample of samples) {
      if (sample.time < startTime || sample.time > endTime) continue
      const value = sample[key]
      if (value == null) {
        flush()
        continue
      }
      const point = {
        x: xFor(sample.time),
        y: height - inset - (height - inset * 2) * Math.min(1, value / ceiling)
      }
      run.push(point)
      last = point
    }
    flush()
    if (!compact && last && width > 0 && height > 0) {
      const size = Math.min(4, width, height)
      ctx.fillStyle = tint
      ctx.fillRect(
        Math.max(0, Math.min(width - size, last.x - size / 2)),
        Math.max(0, Math.min(height - size, last.y - size / 2)),
        size, size
      )
    }
  }
}
