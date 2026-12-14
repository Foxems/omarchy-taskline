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
  readonly property real endTime: points.length ? points[points.length - 1].time : 0
  readonly property real span: points.length > 1 ? endTime - points[0].time : 0
  readonly property bool ready: span > 0
  readonly property var hovered: {
    if (!probe.hovered || !ready) return null
    const t = endTime - span * (1 - probe.point.position.x / Math.max(1,width))
    return points.reduce((a,b) => Math.abs(a.time-t) < Math.abs(b.time-t) ? a : b)
  }
  HoverHandler { id: probe; enabled: !trace.compact }
  Rectangle {
    visible: !!trace.hovered
    height: parent.height
    width: 1
    color: trace.secondary
    x: trace.hovered ? (parent.width-1) * (1-(trace.endTime-trace.hovered.time)/trace.span) : 0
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
    let first = -1, x = 0, y = 0
    ctx.beginPath()
    for (const sample of points) {
      const value = sample[key]
      if (value == null) continue
      x = 1 + (width - 2) * (1 - (endTime - sample.time) / span)
      const inset = compact ? 3 : 2
      y = height - inset - (height - inset * 2) * Math.min(1, value / ceiling)
      if (first < 0) {
        first = x
        ctx.moveTo(x, y)
      } else ctx.lineTo(x, y)
    }
    if (first < 0) return
    ctx.strokeStyle = tint
    ctx.lineWidth = compact ? 1.5 : 2
    ctx.stroke()
    ctx.lineTo(x, height)
    ctx.lineTo(first, height)
    ctx.closePath()
    ctx.fillStyle = Util.alpha(tint, split ? 0.07 : 0.16)
    ctx.fill()
    if (!compact) {
      ctx.fillStyle = tint
      ctx.fillRect(x - 2, y - 2, 4, 4)
    }
  }
}
